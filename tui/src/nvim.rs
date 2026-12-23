//! The Lyrics tab as code (`e`): Neovim with the song typed into a file as it is sung, the row being typed in the
//! middle. The language server complains about each word until it is whole, and the completion menu offers it.

use ratatui::Frame;
use ratatui::buffer::Buffer;
use ratatui::layout::Rect;
use ratatui::style::{Color, Modifier, Style};
use unicode_width::{UnicodeWidthChar, UnicodeWidthStr};

use crate::app::App;
use crate::code::{Kind, Token, file_name, hummed};

const ERROR: Color = Color::Rgb(255, 107, 107);
/// What is heard left the player a moment ago.
const LEAD: u64 = 120;

/// A syntax theme turned from the cover's own hue, each colour light enough for a dark terminal.
struct Colors {
    hue: f32,
    saturation: f32,
}

impl Colors {
    fn of(accent: Color) -> Colors {
        let Color::Rgb(r, g, b) = accent else {
            return Colors {
                hue: 20.0,
                saturation: 0.7,
            };
        };
        let [r, g, b] = [r, g, b].map(|c| c as f32 / 255.0);
        let (hi, lo) = (r.max(g).max(b), r.min(g).min(b));
        let d = hi - lo;
        let hue = if d == 0.0 {
            0.0
        } else if hi == r {
            60.0 * ((g - b) / d).rem_euclid(6.0)
        } else if hi == g {
            60.0 * ((b - r) / d + 2.0)
        } else {
            60.0 * ((r - g) / d + 4.0)
        };
        let saturation = if hi == 0.0 { 0.0 } else { d / hi };
        // A grey cover keeps grey code.
        Colors {
            hue,
            saturation: if saturation < 0.08 {
                saturation
            } else {
                saturation.clamp(0.45, 0.85)
            },
        }
    }

    fn tone(&self, turn: f32, saturation: f32, mut light: f32) -> Color {
        loop {
            let s = self.saturation * saturation;
            let h = (self.hue + turn).rem_euclid(360.0);
            let channel = |n: f32| {
                let k = (n + h / 30.0) % 12.0;
                light - s * light.min(1.0 - light) * (k - 3.0).min(9.0 - k).clamp(-1.0, 1.0)
            };
            let [r, g, b] = [channel(0.0), channel(8.0), channel(4.0)];
            // Blue looks darker than it is.
            if 0.3 * r + 0.59 * g + 0.11 * b > 0.52 || light > 0.95 {
                let byte = |c: f32| (c * 255.0).round() as u8;
                return Color::Rgb(byte(r), byte(g), byte(b));
            }
            light += 0.02;
        }
    }

    fn get(&self, kind: Kind) -> Color {
        match kind {
            Kind::Call => self.tone(0.0, 1.0, 0.66),
            Kind::Argument => self.tone(150.0, 0.9, 0.7),
            Kind::Str => self.tone(40.0, 1.0, 0.7),
            Kind::Keyword | Kind::Operator => self.tone(-70.0, 1.0, 0.68),
            Kind::Number => self.tone(75.0, 1.0, 0.66),
            Kind::Punctuation => self.tone(75.0, 0.45, 0.72),
            Kind::Comment => self.tone(-70.0, 0.4, 0.62),
        }
    }
}

/// [color] at [part] of its brightness.
fn dim(color: Color, part: f32) -> Color {
    match color {
        Color::Rgb(r, g, b) => {
            let [r, g, b] = [r, g, b].map(|c| (c as f32 * part) as u8);
            Color::Rgb(r, g, b)
        }
        c => c,
    }
}

/// A character of a line's code and the token it is of.
type Glyph = (char, usize);

/// A line broken into rows of [width] columns, between words where it can: never before a bracket.
fn rows(code: &[Token], at: u64, width: usize) -> Vec<Vec<Glyph>> {
    let mut units: Vec<Vec<Glyph>> = vec![];
    for (i, t) in code.iter().enumerate() {
        let sticks = t.joined || t.kind == Kind::Punctuation || (i > 0 && code[i - 1].text == "!");
        let mut fresh = !sticks;
        for c in t.text_at(at).chars() {
            // A comment breaks after its spaces, and anywhere in a script without them.
            fresh |= t.kind == Kind::Comment && c.width() == Some(2);
            if fresh || units.is_empty() {
                units.push(vec![]);
            }
            if let Some(unit) = units.last_mut() {
                unit.push((c, i));
            }
            fresh = t.kind == Kind::Comment && c == ' ';
        }
    }
    let columns = |u: &[Glyph]| u.iter().map(|g| g.0.width().unwrap_or(0)).sum::<usize>();
    let mut out: Vec<Vec<Glyph>> = vec![vec![]];
    let mut used = 0;
    for unit in units {
        let text: String = unit.iter().map(|g| g.0).collect();
        let needs = text.trim_end().width();
        // Longer than a whole row: broken wherever it has to be.
        let whole = needs + INDENT <= width;
        if whole && used + needs > width {
            out.push(vec![]);
            used = INDENT;
        }
        if whole {
            used += columns(&unit);
            if let Some(row) = out.last_mut() {
                row.extend(unit);
            }
            continue;
        }
        for g in unit {
            let w = g.0.width().unwrap_or(0);
            if used + w > width {
                out.push(vec![]);
                used = INDENT;
            }
            used += w;
            if let Some(row) = out.last_mut() {
                row.push(g);
            }
        }
    }
    out
}

const INDENT: usize = 4;

/// Not a row of code: how the line above it is said.
const SAID: usize = usize::MAX;

/// How many characters of a line are typed.
fn typed(code: &[Token], at: u64) -> usize {
    let mut n = 0;
    for t in code {
        let len = t.text_at(at).chars().count();
        if at >= t.end {
            n += len;
            continue;
        }
        if at >= t.start {
            n += if t.counts.is_empty() {
                (len as f64 * (at - t.start) as f64 / (t.end - t.start) as f64).ceil() as usize
            } else {
                len
            };
        }
        break;
    }
    n
}

/// What the editor says of a line half typed: the error, from which token on, and the names the word could become.
#[derive(Default)]
struct Hint {
    error: Option<String>,
    from: usize,
    names: Vec<String>,
}

/// The whole name that token [at] is a part of, and where it starts.
fn name_of(code: &[Token], at: usize) -> (usize, String) {
    let from = (0..=at).rev().find(|i| !code[*i].joined).unwrap_or(0);
    let mut name = code[from].text.clone();
    for t in code[from + 1..].iter().take_while(|t| t.joined) {
        name.push_str(&t.text);
    }
    (from, name)
}

fn hint(lines: &[Vec<Token>], line: usize, at: u64) -> Hint {
    let code = &lines[line];
    // Of those that have begun the last that takes time: signs are typed at once.
    let Some(i) = code.iter().rposition(|t| t.start <= at) else {
        return Hint::default();
    };
    if code.last().is_none_or(|t| at >= t.end) {
        return Hint::default();
    }
    let t = &code[i];
    if !t.counts.is_empty() {
        return Hint {
            names: vec![format!("{}*{}", code[i - 4].text, t.text)],
            ..Hint::default()
        };
    }
    let mut error = match t.kind {
        Kind::Operator => Some("Expression expected."),
        Kind::Punctuation if t.text == "." => Some("Identifier expected."),
        Kind::Punctuation if t.text == ", " || t.text.ends_with('(') => {
            Some("Argument expression expected.")
        }
        _ => None,
    }
    .map(str::to_string);
    let mut names = vec![];
    let (from, name) = name_of(code, i);
    let whole = code[i + 1..]
        .iter()
        .take_while(|t| t.joined)
        .last()
        .unwrap_or(t)
        .end;
    if at < whole && t.kind == Kind::Str {
        error = Some("Unterminated string literal.".into());
    } else if at < whole && matches!(t.kind, Kind::Call | Kind::Argument) {
        let before: usize = code[..from].iter().map(|t| t.text.chars().count()).sum();
        let part: String = name
            .chars()
            .take(typed(code, at).saturating_sub(before))
            .collect();
        error = Some(format!("Cannot find name '{part}'."));
        // Then what else the file has so far that starts as it does.
        let first = name.chars().next();
        names.push(name);
        for code in lines[..line].iter().rev() {
            for (j, t) in code.iter().enumerate() {
                if t.joined || !matches!(t.kind, Kind::Call | Kind::Argument) {
                    continue;
                }
                let other = name_of(code, j).1;
                if names.len() < 4 && other.chars().next() == first && !names.contains(&other) {
                    names.push(other);
                }
            }
            if names.len() == 4 {
                break;
            }
        }
    }
    Hint { error, from, names }
}

/// Writes [text] from [x], as much as fits before [end]; gives where it stopped.
fn put(buf: &mut Buffer, x: u16, y: u16, end: u16, text: &str, style: Style) -> u16 {
    if x >= end {
        return x;
    }
    buf.set_stringn(x, y, text, (end - x) as usize, style).0
}

/// Whether nothing is sung for a while at [now], so there is nothing to insert: an intro, a break, humming.
fn rests(app: &App, lines: &[Vec<Token>], times: &[u64], line: Option<usize>, now: u64) -> bool {
    let sung = |i: &usize| {
        let text = app.lyrics.as_ref().and_then(|l| l.lines.get(*i));
        !lines[*i].is_empty() && !text.is_some_and(|l| hummed(&l.1))
    };
    let from = line.map_or(0, |l| l + 1);
    let end = (0..from)
        .rev()
        .find(sung)
        .map_or(0, |i| lines[i].last().map_or(0, |t| t.end));
    // Not between any two lines, or it would flicker.
    let next = (from..lines.len()).find(sung);
    now >= end && next.is_none_or(|i| times[i].saturating_sub(end) >= 2500)
}

pub fn draw(f: &mut Frame, app: &App, lines: &[Vec<Token>], times: &[u64], area: Rect) {
    if area.height < 5 || area.width < 20 {
        return;
    }
    let colors = Colors::of(app.accent);
    let now = app.position() + LEAD;
    let line = times.iter().rposition(|ms| *ms <= now);
    let file = file_name(app.track.as_ref().map_or("", |t| &t.title));
    let buf = f.buffer_mut();
    let end = area.right();
    let call = colors.get(Kind::Call);
    let comment = colors.get(Kind::Comment);
    let bar = Style::default().bg(dim(call, 0.16));

    // The open file's tab.
    buf.set_style(Rect { height: 1, ..area }, bar);
    let open = Style::default().fg(call).add_modifier(Modifier::BOLD);
    put(buf, area.x, area.y, end, &format!(" {file} ● "), open);

    let body = Rect {
        y: area.y + 1,
        height: area.height - 3,
        ..area
    };
    let digits = lines.len().to_string().len();
    // The error's sign, the line's number and a space.
    let gutter = (digits + 3) as u16;
    let left = body.x + gutter;
    let width = body.width.saturating_sub(gutter + 1) as usize;

    let mut said = Hint::default();
    let mut column = 0;
    let mut saved = false;
    let normal = !app.playing || rests(app, lines, times, line, now);
    if let Some(line) = line {
        let code = &lines[line];
        let count = typed(code, now);
        column = count;
        saved = code.last().is_some_and(|t| now >= t.end);
        if !normal {
            said = hint(lines, line, now);
        }
        // The row the cursor is in, then the rows above it, up to the middle.
        let here = rows(code, now, width);
        let mut rest = count;
        let mut row = 0;
        while row + 1 < here.len() && rest >= here[row].len() {
            rest -= here[row].len();
            row += 1;
        }
        let mut above: Vec<(usize, usize, Vec<Glyph>)> = here
            .into_iter()
            .take(row + 1)
            .enumerate()
            .map(|(r, g)| (line, r, g))
            .rev()
            .collect();
        for i in (0..line).rev() {
            if above.len() > body.height as usize / 2 {
                break;
            }
            if let Some(said) = app.said(i) {
                above.push((i, SAID, said.chars().map(|c| (c, 0)).collect()));
            }
            let shown = rows(&lines[i], u64::MAX, width);
            above.extend(shown.into_iter().enumerate().map(|(r, g)| (i, r, g)).rev());
        }
        above.truncate(body.height as usize / 2 + 1);
        let bottom = body.y + above.len() as u16 - 1;
        let mut cursor = left;
        for (up, (i, r, glyphs)) in above.iter().enumerate() {
            let y = bottom - up as u16;
            let active = *i == line;
            if active {
                let on = Style::default().bg(dim(call, 0.12));
                buf.set_style(
                    Rect {
                        y,
                        height: 1,
                        ..body
                    },
                    on,
                );
            }
            if *r == 0 {
                if active && said.error.is_some() {
                    put(buf, body.x, y, end, "E", Style::default().fg(ERROR));
                }
                let number = format!("{:>digits$}", i + 1);
                let shade = if active { comment } else { dim(comment, 0.6) };
                put(buf, body.x + 2, y, end, &number, Style::default().fg(shade));
            }
            let said_row = *r == SAID;
            let mut x = left
                + if *r > 0 && !said_row {
                    INDENT as u16
                } else {
                    0
                };
            let shown = if up == 0 { rest } else { glyphs.len() };
            for (c, token) in glyphs.iter().take(shown) {
                let color = if said_row {
                    comment
                } else {
                    colors.get(lines[*i][*token].kind)
                };
                let mut style = Style::default().fg(if active { color } else { dim(color, 0.6) });
                if active && said.error.is_some() && *token >= said.from {
                    style = style.add_modifier(Modifier::UNDERLINED);
                }
                x = put(buf, x, y, end, c.encode_utf8(&mut [0; 4]), style);
            }
            if up == 0 {
                cursor = x;
            }
        }
        // The brackets an editor closes by itself, then the error at the row's end.
        let text: String = code
            .iter()
            .map(|t| t.text_at(now))
            .collect::<String>()
            .chars()
            .take(count)
            .collect();
        let opened = if saved || code.first().is_some_and(|t| t.kind == Kind::Comment) {
            0
        } else {
            text.matches('(')
                .count()
                .saturating_sub(text.matches(')').count())
        };
        let ghost = Style::default().fg(dim(colors.get(Kind::Punctuation), 0.5));
        let mut x = put(buf, cursor, bottom, end, &")".repeat(opened), ghost);
        if let Some(error) = &said.error {
            x = x.max(cursor + 1) + 2;
            let red = Style::default().fg(dim(ERROR, 0.85));
            put(buf, x, bottom, end, &format!("■ {error}"), red);
        }
        // Blinks once nothing is being typed.
        if (!app.playing || !saved || (now / 530).is_multiple_of(2))
            && let Some(cell) = buf.cell_mut((cursor.min(end - 1), bottom))
        {
            cell.set_style(
                Style::default()
                    .bg(call)
                    .fg(Color::Black)
                    .remove_modifier(Modifier::UNDERLINED),
            );
        }
        // How it is said, along with the typing.
        let mut below = bottom + 1;
        if let Some(text) = app.said(line).filter(|_| below < body.bottom()) {
            let all = code.iter().map(|t| t.text.chars().count()).sum::<usize>();
            let part = (text.chars().count() * count).div_ceil(all.max(1));
            let text: String = text.chars().take(part).collect();
            put(buf, left, below, end, &text, Style::default().fg(comment));
            below += 1;
        }
        for y in below..body.bottom() {
            put(
                buf,
                body.x,
                y,
                end,
                "~",
                Style::default().fg(dim(comment, 0.5)),
            );
        }
        menu(buf, &said.names, &colors, cursor, below, body);
    }

    status(buf, normal, &colors, &file, line, column, &said, area);
    let last = if saved {
        format!(
            ":w  \"{file}\" {}L written",
            line.map_or(0, |line| line + 1)
        )
    } else if !normal {
        "-- INSERT --".into()
    } else {
        String::new()
    };
    put(
        buf,
        area.x,
        area.bottom() - 1,
        end,
        &last,
        Style::default().fg(comment),
    );
}

/// The completion menu under the word being typed: the word itself first, picked.
fn menu(buf: &mut Buffer, names: &[String], colors: &Colors, cursor: u16, y: u16, body: Rect) {
    let Some(wide) = names.iter().map(|n| n.width()).max() else {
        return;
    };
    let wide = (wide + 12).min(body.width as usize) as u16;
    let x = cursor
        .saturating_sub(1)
        .min(body.right() - wide)
        .max(body.x);
    let call = colors.get(Kind::Call);
    for (i, name) in names.iter().enumerate() {
        let y = y + i as u16;
        if y >= body.bottom() {
            return;
        }
        let on = dim(call, if i == 0 { 0.42 } else { 0.2 });
        let row = Rect {
            x,
            y,
            width: wide,
            height: 1,
        };
        buf.set_style(row, Style::default().bg(on));
        put(
            buf,
            x,
            y,
            x + wide,
            &" ".repeat(wide as usize),
            Style::default(),
        );
        let source = match i {
            _ if name.contains('*') => "[Emmet]",
            0 => "[LSP]",
            _ => "[Buffer]",
        };
        let from = x + wide - source.len() as u16 - 1;
        let text = Style::default().fg(Color::Rgb(230, 230, 235));
        put(buf, x + 1, y, from, name, text);
        let shade = Style::default().fg(colors.get(Kind::Comment));
        put(buf, from, y, x + wide, source, shade);
    }
}

#[allow(clippy::too_many_arguments)]
fn status(
    buf: &mut Buffer,
    normal: bool,
    colors: &Colors,
    file: &str,
    line: Option<usize>,
    column: usize,
    said: &Hint,
    area: Rect,
) {
    let y = area.bottom() - 2;
    let mode = colors.get(if normal { Kind::Str } else { Kind::Call });
    let on = Style::default()
        .bg(mode)
        .fg(Color::Black)
        .add_modifier(Modifier::BOLD);
    let plain = Style::default().fg(colors.get(Kind::Punctuation));
    let row = Rect {
        y,
        height: 1,
        ..area
    };
    buf.set_style(row, Style::default().bg(dim(mode, 0.16)));
    let at = format!(" {}:{} ", line.map_or(0, |l| l + 1), column + 1);
    let end = area.right() - at.len() as u16;
    let name = if normal { " NORMAL " } else { " INSERT " };
    let x = put(buf, area.x, y, end, name, on);
    put(buf, end, y, area.right(), &at, on);
    let from = end.saturating_sub(16).max(x);
    put(buf, x + 1, y, from, file, plain);
    let errors = if said.error.is_some() {
        put(buf, from, y, end, "E:1", Style::default().fg(ERROR))
    } else {
        put(buf, from, y, end, "E:0", plain)
    };
    put(buf, errors + 2, y, end, "tsserver", plain);
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::app::Tab;
    use ratatui::{Terminal, backend::TestBackend};
    use serde_json::json;

    /// The Lyrics tab at [ms], through what the app would send.
    fn screen(ms: u64, playing: bool, width: u16) -> String {
        let mut app = App::new();
        app.tab = Tab::Lyrics;
        app.show_cover = false;
        app.code_mode = true;
        let status = |ms: u64| {
            json!({"type": "status", "playing": playing, "positionMs": ms, "durationMs": 60000,
                "track": {"id": "a", "title": "In another life"}})
        };
        app.event(status(ms));
        let tag = app.outbox.iter().find(|r| r.1 == "lyrics").unwrap().0;
        app.reply(
            tag,
            Ok(json!({"lines": [
                {"ms": 1000, "text": "I love you", "words": [[1000, 1400, "I "], [1400, 2000, "lo"], [2000, 2400, "ve "], [2400, 3000, "you"]]},
                {"ms": 4000, "text": "la la la la"},
                {"ms": 8000, "text": "I don't know where the river goes when all the city lights are sleeping"},
                {"ms": 16000, "text": "その先に"},
                {"ms": 20000, "text": ""},
            ]})),
        );
        let tag = app
            .outbox
            .iter()
            .find(|r| r.1 == "lyrics.extras")
            .unwrap()
            .0;
        app.reply(
            tag,
            Ok(json!({"lines": [{}, {}, {}, {"romanized": "sono saki ni"}, {}]})),
        );
        app.event(status(ms));
        let mut terminal = Terminal::new(TestBackend::new(width, 20)).unwrap();
        terminal.draw(|f| crate::ui::draw(f, &app)).unwrap();
        let buffer = terminal.backend().buffer();
        let text: Vec<String> = buffer
            .content
            .chunks(width as usize)
            .map(|row| row.iter().map(|c| c.symbol()).collect::<String>())
            .collect();
        text.join("\n")
    }

    #[test]
    fn types_the_line_as_it_is_sung() {
        let half = screen(1700, true, 80);
        assert!(half.contains("inAnotherLife.ts"), "{half}");
        assert!(half.contains("E 1 i.lo"), "{half}");
        assert!(half.contains("■ Cannot find name 'lo"), "{half}");
        assert!(half.contains("[LSP]") && half.contains("E:1"), "{half}");
        assert!(!half.contains("you"), "not sung yet: {half}");
        let done = screen(3100, true, 80);
        assert!(done.contains("  1 i.love(you)"), "{done}");
        assert!(
            done.contains("E:0") && done.contains("1L written"),
            "{done}"
        );
        let paused = screen(1700, false, 80);
        assert!(
            paused.contains("NORMAL") && !paused.contains("[LSP]"),
            "{paused}"
        );
        assert!(screen(4500, true, 80).contains("la*4"));
        // Nothing to insert after the last words.
        assert!(screen(4500, true, 80).contains("INSERT"));
        assert!(screen(40000, true, 80).contains("NORMAL"));
    }

    #[test]
    fn long_lines_wrap_and_small_terminals_hold() {
        let long = screen(15900, true, 44);
        assert!(long.contains("  3 i.dontKnow(where =>"), "{long}");
        assert!(long.contains("allTheCity"), "{long}");
        let japanese = screen(18900, true, 80);
        // Two columns a character: the terminal's buffer holds an empty one after each.
        assert!(
            japanese.replace(' ', "").contains("4その先に()"),
            "{japanese}"
        );
        assert!(japanese.contains("\n    sono saki ni "), "{japanese}");
        assert!(screen(21000, true, 80).contains("\n    sono saki ni "));
        for width in [1, 12, 31, 200] {
            for ms in [0, 1700, 12000, 21000] {
                screen(ms, true, width);
            }
        }
    }
}
