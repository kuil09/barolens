# Full-screen first translation verification

Use only a synthetic browser document or a paused local test video. Run in a logged-in macOS desktop session with screen recording permission and the installed Korean and Taiwan Traditional Chinese language packs. A remote shell with zero online displays is not a valid substitute.

| Starting condition | Required outcome |
| --- | --- |
| Launch over a browser already in full-screen; select Traditional Chinese input and Korean output. | One Start produces the first translated text without focus switching. |
| Repeat with Korean input and Taiwan Traditional Chinese output. | Same; language availability is checked separately in each direction. |
| Repeat on a second monitor, with focus on the other monitor before app launch. | Output comes from the screen that contains the capture area. Display unique test text on each screen to distinguish them. |
| Immediately switch Spaces or focus away and back after Start, before a complete frame. | First translation arrives without a second Start; no old frame reappears. |
| Repeat an unchanged Space/focus transition after translation is visible. | Translation remains available; unrelated display notifications do not restart capture. |
| Explicit Pause, then switch Spaces. | The app remains paused. |

Record the time for Start → complete frame → first OCR → visible translation, and capture the displayed status if a phase is missing. Distinguish a missing screen capture from an OCR result filtered as outside the source language, a missing language pack, and a translation error. Do not record private screen content. Repeat each case after relaunch and with mixed English tickers in an otherwise Traditional Chinese test line.

For isolated checks: run the Geometry tests, the Traditional Chinese Vision fixture, and the opt-in `installedTaiwanTraditionalChineseTranslatesInBothDirections` test with `BAROLENS_TEST_INSTALLED_LANGUAGES=1`. The opt-in test is for text translation only and does not verify capture or rendered overlays.
