# LinkedIn and Instagram Story videos

`nofeed-linkedin.mp4`: 26 s, 1080 × 1350 (4:5, the tallest shape LinkedIn's feed
shows), 30 fps. Captioned, because the feed plays muted; the captions carry it without sound.

`nofeed-story.mp4`: the same cut laid out for an Instagram Story, 1080 × 1920 (9:16).
Captions stay between 250 and 1580 px, clear of Instagram's own controls, and the end
card leaves room under "On the App Store" for a link sticker.

`music.swift` writes the soundtrack: a slow pad and felt piano, synthesized from scratch
with no samples, so there is nothing to license. Its chords change with the shots.

`./build.sh` rebuilds both. `render.swift` holds the captions, timing and layout.

`takes/` are Simulator recordings (`xcrun simctl io <udid> recordVideo`) of the 2.4
DEBUG build with the demo-data launch arguments in `../appstore/README.md`:

| Take | What it shows |
|---|---|
| `t2-phone`, `t2-watch` | One session started on the iPhone, recorded on it and its paired Watch together |
| `t3-phone` | Insights: the garden, then a scroll to the focus score |
| `t4-phone` | The block screen. iOS can't raise the real one on Simulator, so this is `NoFeedPreviewBlockScreen`, which shows the same text |
| `t5-phone` | Leaving the app for a Home Screen with both widgets |

Drawn on top, not recorded: the device bodies, the tap rings, and a black patch over
the Watch Simulator's clock and "disconnected" icon.

This is not an App Store app preview: those must be 886 × 1920, 15–30 s, and footage
of the app alone, without device frames.
