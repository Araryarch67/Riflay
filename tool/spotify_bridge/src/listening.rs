//! Tells Spotify a song was listened to, so it counts in the account's history (Recently played, Wrapped).
//!
//! The event is the desktop app's `RawCoreStream`, sent to Spotify's event receiver as librespot PR #1759 does
//! (closed unmerged). Only songs whose audio this bridge served are reported: the receiver accepts other events
//! too, but history keeps a listen only when its audio_id and client version look like the desktop app's.
use std::{
    io::Write,
    time::{Duration, Instant, SystemTime},
};

use bytes::Bytes;
use data_encoding::HEXLOWER;
use flate2::{write::GzEncoder, Compression};
use http::{header, Method, Request};
use librespot_core::{config, Error, FileId, Session, SpotifyUri};
use librespot_protocol::extension_kind::ExtensionKind;
use protobuf::Message;
use sha1::{Digest, Sha1};
use uuid::Uuid;

use crate::proto::{
    events::{
        event_envelope::EventFragment, ApplicationDesktop, AudioFiles, ClientId, DeviceDesktop, EventEnvelope,
        InstallationId, MonotonicClock, PublishEventsRequest, PublishEventsResponse, Sdk, Time,
    },
    raw_core_stream::RawCoreStream,
};

// The desktop app's identity in the event; history drops listens from versions it doesn't know (PR #1759).
const VERSION: &str = "1.2.96.518";
const VERSION_CODE: i64 = 129600518;
const CORE_VERSION: i64 = 6005400000002005;
const SDK: &str = "0.9.4-rl-essopt-loginsend-onlinesend-bcdsend-heartbeat300.0s/30.0s-modern-payload125kB-batch100";
const RECEIVER: &str = "https://spclient.wg.spotify.com/gabo-receiver-service/v3/events/";

/// One listen: `played` is the time actually heard (seeks add nothing), measured by Riflay.
pub struct Listen {
    pub uri: SpotifyUri,
    pub file: FileId,
    pub audio_format: String,
    pub started_at: SystemTime,
    pub ended_at: SystemTime,
    pub played: Duration,
    /// The song played to its end (else it was skipped or stopped).
    pub finished: bool,
}

fn millis(time: SystemTime) -> i64 {
    time.duration_since(SystemTime::UNIX_EPOCH).unwrap_or_default().as_millis().min(i64::MAX as u128) as i64
}

fn stream_message(listen: &Listen, audio_id: &[u8], player_session: &[u8]) -> RawCoreStream {
    let played = listen.played.as_millis().min(i32::MAX as u128) as i32;
    let uri = listen.uri.to_string();
    let mut m = RawCoreStream::new();
    m.set_playback_id(Uuid::new_v4().as_bytes().to_vec());
    m.set_parent_playback_id(vec![0; 16]);
    m.set_stream_id(Uuid::new_v4().as_bytes().to_vec());
    m.set_media_id(listen.file.0.to_vec());
    m.set_audio_id(HEXLOWER.encode(audio_id).into_bytes());
    m.set_media_type("audio".into());
    m.set_video_session_id(String::new());
    m.set_content_uri(uri.clone());
    m.set_play_context(uri);
    m.set_displayed_content_uri(String::new());
    m.set_audio_format(listen.audio_format.clone());
    m.set_playback_start_time(millis(listen.started_at));
    m.set_end_timestamp(millis(listen.ended_at));
    m.set_ms_played(played);
    m.set_ms_played_nominal(played);
    for zero in [
        RawCoreStream::set_ms_played_overlapping,
        RawCoreStream::set_ms_played_video,
        RawCoreStream::set_ms_played_fullscreen,
        RawCoreStream::set_ms_played_external,
        RawCoreStream::set_ms_played_nominal_overlapping,
        RawCoreStream::set_ms_narration_overlapping,
        RawCoreStream::set_ms_trimmed,
        RawCoreStream::set_ms_nominal_trimmed,
    ] {
        zero(&mut m, 0);
    }
    m.set_reason_start("playbtn".into());
    m.set_reason_end(if listen.finished { "trackdone" } else { "endplay" }.into());
    m.set_source_start("librespot".into());
    m.set_source_end("librespot".into());
    m.set_referrer("unknown".into());
    m.set_provider("context".into());
    m.set_streaming_rule("none".into());
    for no in [
        RawCoreStream::set_live,
        RawCoreStream::set_content_is_downloaded,
        RawCoreStream::set_incognito_mode,
        RawCoreStream::set_client_offline_at_stream_start,
        RawCoreStream::set_social_listening,
    ] {
        no(&mut m, false);
    }
    m.set_is_assumed_premium(true);
    m.set_connect_controller_device_id_v2("local".into());
    m.set_core_version(CORE_VERSION);
    m.set_core_bundle("full".into());
    m.set_playback_stack("boombox".into());
    m.playback_stacks = vec!["boombox".into()];
    m.set_orchestration_stack("context-player".into());
    m.set_controlling_device_brand("librespot".into());
    m.set_controlling_device_model("librespot".into());
    m.set_controlling_device_type("computer".into());
    m.set_player_session_id(HEXLOWER.encode(player_session));
    m
}

/// The receiver answers 200 even when it refuses an event: the refusal is in the body.
/// `Err(true)` when it may be taken on a later try.
fn refusal(body: &[u8]) -> Result<(), (bool, String)> {
    let response = PublishEventsResponse::parse_from_bytes(body).map_err(|e| (false, e.to_string()))?;
    match response.error.first() {
        Some(e) => Err((e.transient, format!("event refused (reason {})", e.reason))),
        None => Ok(()),
    }
}

/// Reports listens for one session; its sequence numbers keep each listen distinct, retries included.
pub struct Reporter {
    session: Session,
    app_session: Vec<u8>,
    sequence_id: Vec<u8>,
    sequence: i64,
    clock: Instant,
}

impl Reporter {
    pub fn new(session: Session) -> Self {
        let sequence_id = [Uuid::new_v4().as_bytes().as_slice(), &Uuid::new_v4().as_bytes()[..4]].concat();
        Self { session, app_session: Uuid::new_v4().as_bytes().to_vec(), sequence_id, sequence: 0, clock: Instant::now() }
    }

    pub fn is_for(&self, session: &Session) -> bool {
        self.session.session_id() == session.session_id()
    }

    pub async fn report(&mut self, listen: &Listen) -> Result<(), Error> {
        let data = self.session.spclient().get_metadata(ExtensionKind::AUDIO_FILES, &listen.uri).await?;
        let audio_id = AudioFiles::parse_from_bytes(&data)?.audio_id;
        if audio_id.is_empty() {
            return Err(Error::failed_precondition("no audio_id for this song"));
        }
        self.sequence += 1;
        let body = self.envelope(listen, &audio_id)?;
        for attempt in 0..3u32 {
            match refusal(&self.publish(&body).await?) {
                Ok(()) => return Ok(()),
                Err((true, _)) if attempt < 2 => tokio::time::sleep(Duration::from_secs(1 << attempt)).await,
                Err((transient, why)) => {
                    return Err(if transient { Error::unavailable(why) } else { Error::failed_precondition(why) })
                }
            }
        }
        unreachable!()
    }

    fn envelope(&self, listen: &Listen, audio_id: &[u8]) -> Result<Vec<u8>, Error> {
        fn fragment(name: &str, message: &impl Message) -> Result<EventFragment, Error> {
            let mut f = EventFragment::new();
            f.name = name.into();
            f.data = message.write_to_bytes()?;
            Ok(f)
        }
        let s = &self.session;
        let mut client = ClientId::new();
        client.value = HEXLOWER.decode(s.client_id().as_bytes()).map_err(Error::invalid_argument)?;
        let mut installation = InstallationId::new();
        installation.value = Sha1::digest(s.device_id().as_bytes())[..16].to_vec();
        let mut app = ApplicationDesktop::new();
        app.version_string = VERSION.into();
        app.version_code = VERSION_CODE;
        app.session_id = self.app_session.clone();
        let mut device = DeviceDesktop::new();
        device.platform_type = config::OS.into();
        device.device_manufacturer = "librespot".into();
        device.device_model = "librespot".into();
        device.device_id = s.device_id().into();
        device.os_version = config::os_version();
        let mut time = Time::new();
        time.value = millis(listen.ended_at);
        let mut monotonic = MonotonicClock::new();
        monotonic.id = 1;
        monotonic.value = self.clock.elapsed().as_millis().min(i64::MAX as u128) as i64;
        let mut sdk = Sdk::new();
        sdk.version_name = SDK.into();
        sdk.type_ = "cpp".into();
        let mut no_context = EventFragment::new();
        no_context.name = "context_client_context_id".into();

        let mut envelope = EventEnvelope::new();
        envelope.event_name = "RawCoreStream".into();
        envelope.sequence_id = self.sequence_id.clone();
        envelope.sequence_number = self.sequence;
        envelope.event_fragment = vec![
            fragment("message", &stream_message(listen, audio_id, &self.app_session))?,
            fragment("context_client_id", &client)?,
            fragment("context_installation_id", &installation)?,
            fragment("context_application_desktop", &app)?,
            fragment("context_device_desktop", &device)?,
            fragment("context_time", &time)?,
            fragment("context_monotonic_clock", &monotonic)?,
            fragment("context_sdk", &sdk)?,
            no_context,
        ];
        let mut request = PublishEventsRequest::new();
        request.event = vec![envelope];
        let mut gzip = GzEncoder::new(Vec::new(), Compression::default());
        gzip.write_all(&request.write_to_bytes()?)?;
        Ok(gzip.finish()?)
    }

    async fn publish(&self, body: &[u8]) -> Result<Bytes, Error> {
        let s = &self.session;
        let token = s.login5().auth_token().await?;
        let platform = match config::OS {
            "windows" => "Win32",
            "macos" => "OSX",
            _ => "Linux",
        };
        let mut request = Request::builder()
            .method(Method::POST)
            .uri(RECEIVER)
            .header(header::CONTENT_TYPE, "application/x-protobuf")
            .header(header::CONTENT_ENCODING, "gzip")
            .header(header::CONTENT_LENGTH, body.len())
            .header(header::AUTHORIZATION, format!("{} {}", token.token_type, token.access_token))
            .header("app-platform", platform)
            .header("spotify-app-version", VERSION_CODE.to_string());
        if let Ok(client_token) = s.spclient().client_token().await {
            request = request.header("client-token", client_token);
        }
        let request = request.body(Bytes::copy_from_slice(body)).map_err(Error::invalid_argument)?;
        s.http_client().request_body(request).await
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn listen() -> Listen {
        Listen {
            uri: SpotifyUri::from_uri("spotify:track:72AZ3V52rs9NfgMNhALxln").unwrap(),
            file: FileId([0x17; 20]),
            audio_format: "OGG_VORBIS_320".into(),
            started_at: SystemTime::UNIX_EPOCH + Duration::from_millis(1_700_000_000_000),
            ended_at: SystemTime::UNIX_EPOCH + Duration::from_millis(1_700_000_180_000),
            played: Duration::from_millis(32_125),
            finished: false,
        }
    }

    #[test]
    fn the_listen_goes_on_the_wire_as_heard() {
        let encoded = stream_message(&listen(), &[0xab; 16], &[1; 16]).write_to_bytes().unwrap();
        let m = RawCoreStream::parse_from_bytes(&encoded).unwrap();
        assert_eq!(m.ms_played(), 32_125);
        assert_eq!(m.ms_played_nominal(), 32_125);
        assert_eq!(m.media_id(), &[0x17; 20]);
        assert_eq!(m.audio_id(), b"abababababababababababababababab");
        assert_eq!(m.content_uri(), "spotify:track:72AZ3V52rs9NfgMNhALxln");
        assert_eq!(m.playback_start_time(), 1_700_000_000_000);
        assert_eq!(m.end_timestamp(), 1_700_000_180_000);
        assert_eq!(m.reason_end(), "endplay");
        assert_eq!(m.playback_id().len(), 16);
    }

    #[test]
    fn a_refusal_in_a_200_body_is_an_error() {
        assert!(refusal(&[]).is_ok());
        // error[0] { reason: 2 }: permanent.
        assert_eq!(refusal(&[0x0a, 0x02, 0x18, 0x02]).unwrap_err().0, false);
        // error[0] { transient: true, reason: 2 }.
        assert_eq!(refusal(&[0x0a, 0x04, 0x10, 0x01, 0x18, 0x02]).unwrap_err().0, true);
    }
}
