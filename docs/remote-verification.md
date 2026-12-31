# Remote verification workflow

How to drive and read a running WoW client from another machine without
sending full screenshots around.

## Why

A full 1920x1080 PNG is 2-3 MB and needs an image read to interpret. Chat
output is the fastest feedback channel available, but the visible chat area is
only a few hundred pixels tall. Cropping it cuts transfer and review cost by
roughly an order of magnitude.

## Constraints discovered in session

| Constraint | Evidence |
|---|---|
| Chat input box hard limit **255 characters** | a 430-char `/script` was silently truncated, producing `"<eof>" expected near` errors |
| SavedVariables are written on **logout, quit, or `/reload`** | https://warcraft.wiki.gg/wiki/Saving_variables_between_game_sessions |
| `/reload` re-reads **already loaded** addon files; **new** addons need a client restart | https://warcraft.wiki.gg/wiki/API:C_UI.Reload |
| `/dump` output lands in chat and survives better than `print()` | observed; `print()` was repeatedly buried by trade spam |
| Synthetic mouse clicks are unreliable while the gamepad cursor is captured | observed: map close button clicks did not register |
| `GetBindingAction` does **not** report override bindings | so it cannot prove a `SetOverrideBindingClick` failed |

## Tool

`tools/wchat.sh "<command>" [outfile]`

Opens chat, wipes leftover input, types the command, submits, then crops the
bottom-left chat region (860x300) to a PNG.

```sh
ssh <wow-host> "tools/wchat.sh \"/dump GetBindingAction(\\\"PAD4\\\")\""
```

Rules for commands:

- keep total length **under 255 characters**
- prefer short `dump(...)` expressions over long `/script` bodies
- build long strings with `string.char()` bytes instead of typing non-ASCII
  (xdotool dropped Hangul characters under load)

## Reading results

```sh
ssh <wow-host> "cat /tmp/wchat.png" > /tmp/wchat.png
```

## Status

Authored on the host and syntax checked. **Not yet exercised against a live
client** (the game session ended before the first run). The `sleep` timings are
unverified starting points.
