// JNI bridge from DiscordSdk.kt to Discord's Social SDK (C++ only). Callbacks run inside RunCallbacks, which
// DiscordSdk pumps on the main thread, so the JNIEnv of that thread is used for every call back into Kotlin.
#include <jni.h>
#include <memory>
#include <string>

#define DISCORDPP_IMPLEMENTATION
#include "discordpp.h"

namespace {

JavaVM *vm = nullptr;
jobject host = nullptr; // the DiscordSdk object
std::shared_ptr<discordpp::Client> client;
uint64_t appId = 0;

JNIEnv *env() {
    JNIEnv *e = nullptr;
    vm->GetEnv(reinterpret_cast<void **>(&e), JNI_VERSION_1_6);
    return e;
}

std::string text(JNIEnv *e, jstring s) {
    const char *chars = e->GetStringUTFChars(s, nullptr);
    std::string out(chars);
    e->ReleaseStringUTFChars(s, chars);
    return out;
}

void status(const char *state) {
    JNIEnv *e = env();
    jclass c = e->GetObjectClass(host);
    jstring s = e->NewStringUTF(state);
    e->CallVoidMethod(host, e->GetMethodID(c, "onStatus", "(Ljava/lang/String;)V"), s);
    e->DeleteLocalRef(s);
    e->DeleteLocalRef(c);
}

void useToken(const std::string &access) {
    client->UpdateToken(discordpp::AuthorizationTokenType::Bearer, access, [](auto result) {
        if (result.Successful()) client->Connect();
        else status("offline");
    });
}

// What GetToken and RefreshToken answer: new tokens are saved (encrypted) by Kotlin, then used.
void onToken(discordpp::ClientResult result, const std::string &access, const std::string &refresh, int32_t expiresIn) {
    if (!result.Successful()) {
        // invalid_grant (HTTP 400) for a revoked, expired or banned link; a network error is only offline.
        status(result.Retryable() ? "offline" : "revoked");
        return;
    }
    JNIEnv *e = env();
    jclass c = e->GetObjectClass(host);
    jstring a = e->NewStringUTF(access.c_str());
    jstring r = e->NewStringUTF(refresh.c_str());
    e->CallVoidMethod(host, e->GetMethodID(c, "onTokens", "(Ljava/lang/String;Ljava/lang/String;I)V"), a, r, expiresIn);
    e->DeleteLocalRef(a);
    e->DeleteLocalRef(r);
    e->DeleteLocalRef(c);
    useToken(access);
}

} // namespace

extern "C" {

JNIEXPORT jint JNI_OnLoad(JavaVM *jvm, void *) {
    vm = jvm;
    return JNI_VERSION_1_6;
}

JNIEXPORT void JNICALL Java_dev_riflay_riflay_DiscordSdk_nativeInit(JNIEnv *e, jobject thiz, jlong id) {
    if (client) return;
    host = e->NewGlobalRef(thiz);
    appId = static_cast<uint64_t>(id);
    client = std::make_shared<discordpp::Client>();
    // Social SDK 1.10+: an installed, signed-in Discord app shows the presence even before the link.
    client->SetApplicationId(appId);
    client->SetStatusChangedCallback([](auto state, auto error, auto detail) {
        if (state == discordpp::Client::Status::Ready) {
            status("connected");
        } else if (state == discordpp::Client::Status::Disconnected && error != discordpp::Client::Error::None) {
            // 4004: the gateway refused the token (access revoked in Discord's Authorized Apps).
            status(detail == 4004 ? "revoked" : "offline");
        }
    });
}

JNIEXPORT void JNICALL Java_dev_riflay_riflay_DiscordSdk_nativeRunCallbacks(JNIEnv *, jobject) {
    discordpp::RunCallbacks();
}

JNIEXPORT void JNICALL Java_dev_riflay_riflay_DiscordSdk_nativeAuthorize(JNIEnv *, jobject) {
    // PKCE: the app is a public client, so no client secret is needed (or shipped) to swap the code for tokens.
    auto verifier = client->CreateAuthorizationCodeVerifier();
    discordpp::AuthorizationArgs args{};
    args.SetClientId(appId);
    args.SetScopes(discordpp::Client::GetDefaultPresenceScopes());
    args.SetCodeChallenge(verifier.Challenge());
    client->Authorize(args, [verifier](auto result, auto code, auto redirectUri) {
        if (!result.Successful()) {
            status("disconnected"); // cancelled, or Discord said no
            return;
        }
        client->GetToken(appId, code, verifier.Verifier(), redirectUri,
                         [](auto result, auto access, auto refresh, auto, auto expiresIn, auto) {
                             onToken(result, access, refresh, expiresIn);
                         });
    });
}

JNIEXPORT void JNICALL Java_dev_riflay_riflay_DiscordSdk_nativeConnect(JNIEnv *e, jobject, jstring access) {
    status("connecting");
    useToken(text(e, access));
}

JNIEXPORT void JNICALL Java_dev_riflay_riflay_DiscordSdk_nativeRefresh(JNIEnv *e, jobject, jstring refresh) {
    status("connecting");
    client->RefreshToken(appId, text(e, refresh), [](auto result, auto access, auto refresh, auto, auto expiresIn, auto) {
        onToken(result, access, refresh, expiresIn);
    });
}

JNIEXPORT void JNICALL Java_dev_riflay_riflay_DiscordSdk_nativeDisconnect(JNIEnv *e, jobject, jstring access) {
    client->ClearRichPresence();
    auto token = text(e, access);
    if (!token.empty()) client->RevokeToken(appId, token, [](auto) {});
    client->Disconnect();
}

JNIEXPORT void JNICALL Java_dev_riflay_riflay_DiscordSdk_nativeClear(JNIEnv *, jobject) {
    client->ClearRichPresence();
}

JNIEXPORT void JNICALL Java_dev_riflay_riflay_DiscordSdk_nativeSetActivity(
    JNIEnv *e, jobject, jint type, jint statusDisplayType, jstring details, jstring detailsUrl, jstring state,
    jstring stateUrl, jlong start, jlong end, jstring largeImage, jstring largeText, jstring largeUrl,
    jstring smallImage, jstring smallText, jobjectArray buttonLabels, jobjectArray buttonUrls) {
    discordpp::Activity activity;
    activity.SetType(static_cast<discordpp::ActivityTypes>(type));
    activity.SetStatusDisplayType(static_cast<discordpp::StatusDisplayTypes>(statusDisplayType));
    // Empty means "not set" (Kotlin turns Dart's nulls into "").
    auto set = [e](jstring s, auto apply) {
        auto t = text(e, s);
        if (!t.empty()) apply(t);
    };
    set(details, [&](auto t) { activity.SetDetails(t); });
    set(detailsUrl, [&](auto t) { activity.SetDetailsUrl(t); });
    set(state, [&](auto t) { activity.SetState(t); });
    set(stateUrl, [&](auto t) { activity.SetStateUrl(t); });
    if (start > 0 || end > 0) {
        discordpp::ActivityTimestamps times;
        if (start > 0) times.SetStart(static_cast<uint64_t>(start));
        if (end > 0) times.SetEnd(static_cast<uint64_t>(end));
        activity.SetTimestamps(times);
    }
    discordpp::ActivityAssets assets;
    set(largeImage, [&](auto t) { assets.SetLargeImage(t); });
    set(largeText, [&](auto t) { assets.SetLargeText(t); });
    set(largeUrl, [&](auto t) { assets.SetLargeUrl(t); });
    set(smallImage, [&](auto t) { assets.SetSmallImage(t); });
    set(smallText, [&](auto t) { assets.SetSmallText(t); });
    activity.SetAssets(assets);
    for (jsize i = 0; i < e->GetArrayLength(buttonLabels); i++) {
        auto label = static_cast<jstring>(e->GetObjectArrayElement(buttonLabels, i));
        auto url = static_cast<jstring>(e->GetObjectArrayElement(buttonUrls, i));
        discordpp::ActivityButton button;
        button.SetLabel(text(e, label));
        button.SetUrl(text(e, url));
        activity.AddButton(button);
        e->DeleteLocalRef(label);
        e->DeleteLocalRef(url);
    }
    client->UpdateRichPresence(activity, [](auto) {});
}

} // extern "C"
