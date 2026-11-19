# karabiner.json
## Canonical shortcuts
<dt><kbd>⌘</kbd> + <kbd>P</kbd></dt><dd>Quick open</dd>
<dt><kbd>⌘</kbd> + <kbd>K</kbd></dt><dd>Quick command</dd>
<dt><kbd>⌘</kbd> + <kbd>\\</kbd></dt><dd>Left sidebar</dd>
<dt><kbd>⌘</kbd> + <kbd>⇧</kbd> + <kbd>\\</kbd></dt><dd>Right sidebar</dd>
<dt><kbd>⌃</kbd> + <kbd>\`</kbd></dt><dd>Terminal</dd>
<dt><kbd>⌘</kbd> + <kbd>⇧</kbd> + <kbd>,</kbd></dt><dd>Copy link / path</dd>
<dt><kbd>⌘</kbd> + <kbd>J</kbd></dt><dd>New AI chat (Notion native; Zed <code>agent::NewThread</code>)</dd>

## Covered apps
- Claude Desktop
- ChatGPT / Codex
- Linear
- Slack
- Spotify
- Cot Editor
- Outlook
- Finder
- Cursor (not installed on this Mac; rules kept)
- Notion
- Google Chrome
- Obsidian: no Karabiner rules; the same keys are bound natively in the vault's `.obsidian/hotkeys.json`
- Zed: no Karabiner rules; the same keys are bound natively in `home/.config/zed/keymap.json`

## Actual mapping

| App (bundle ID)                                                   | From                                        | To                                                                     |
| ----------------------------------------------------------------- | ------------------------------------------- | ---------------------------------------------------------------------- |
| **Quick open — <kbd>⌘</kbd> + <kbd>P</kbd>**                      |                                             |                                                                        |
| `com.openai.codex`                                                | <kbd>⌘</kbd> + <kbd>P</kbd>                 | <kbd>⌘</kbd> + <kbd>K</kbd>                                            |
| `com.linear`                                                      | <kbd>⌘</kbd> + <kbd>P</kbd>                 | <kbd>⌘</kbd> + <kbd>K</kbd>                                            |
| `com.tinyspeck.slackmacgap`                                       | <kbd>⌘</kbd> + <kbd>P</kbd>                 | <kbd>⌘</kbd> + <kbd>K</kbd>                                            |
| `com.coteditor.CotEditor`                                         | <kbd>⌘</kbd> + <kbd>P</kbd>                 | <kbd>⌘</kbd> + <kbd>K</kbd>                                            |
| `com.anthropic.claudefordesktop`                                  | <kbd>⌘</kbd> + <kbd>P</kbd>                 | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>K</kbd>                             |
| `com.spotify.client`                                              | <kbd>⌘</kbd> + <kbd>P</kbd>                 | <kbd>⌘</kbd> + <kbd>L</kbd>                                            |
| `com.microsoft.Outlook`                                           | <kbd>⌘</kbd> + <kbd>P</kbd>                 | <kbd>⌥</kbd> + <kbd>⌘</kbd> + <kbd>F</kbd>                             |
| `com.apple.finder`                                                | <kbd>⌘</kbd> + <kbd>P</kbd>                 | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>G</kbd>                             |
| `com.google.Chrome`                                               | <kbd>⌘</kbd> + <kbd>P</kbd>                 | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>A</kbd>                             |
| **Command palette — <kbd>⌘</kbd> + <kbd>K</kbd>**                 |                                             |                                                                        |
| `com.todesktop.230313mzl4w4u92`                                   | <kbd>⌘</kbd> + <kbd>K</kbd>                 | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>P</kbd>                             |
| **Left sidebar — <kbd>⌘</kbd> + <kbd>\\</kbd>**                   |                                             |                                                                        |
| `com.apple.finder`                                                | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>⌃</kbd> + <kbd>⌘</kbd> + <kbd>S</kbd>                             |
| `com.coteditor.CotEditor`                                         | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>⌃</kbd> + <kbd>⌘</kbd> + <kbd>S</kbd>                             |
| `com.openai.codex`                                                | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>S</kbd>                             |
| `com.linear`                                                      | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>[</kbd>                                                           |
| `com.tinyspeck.slackmacgap`                                       | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>D</kbd>                             |
| `com.microsoft.Outlook`                                           | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>[</kbd>                             |
| `com.spotify.client`                                              | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>⌥</kbd> + <kbd>⇧</kbd> + <kbd>L</kbd>                             |
| `com.anthropic.claudefordesktop`                                  | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>⌘</kbd> + <kbd>B</kbd>                                            |
| `com.todesktop.230313mzl4w4u92`                                   | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>⌘</kbd> + <kbd>B</kbd>                                            |
| `com.google.Chrome`                                               | <kbd>⌘</kbd> + <kbd>\\</kbd>                | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>L</kbd>                             |
| **Right sidebar — <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>\\</kbd>**   |                                             |                                                                        |
| `com.todesktop.230313mzl4w4u92`                                   | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>\\</kbd> | <kbd>⌥</kbd> + <kbd>⌘</kbd> + <kbd>B</kbd>                             |
| `com.linear`                                                      | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>\\</kbd> | <kbd>]</kbd>                                                           |
| `notion.id`                                                       | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>\\</kbd> | <kbd>⌘</kbd> + <kbd>J</kbd>                                            |
| `com.microsoft.Outlook`                                           | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>\\</kbd> | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>]</kbd>                             |
| `com.apple.finder`                                                | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>\\</kbd> | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>P</kbd>                             |
| `com.spotify.client`                                              | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>\\</kbd> | <kbd>⌥</kbd> + <kbd>⇧</kbd> + <kbd>R</kbd>                             |
| `com.coteditor.CotEditor`                                         | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>\\</kbd> | <kbd>⌘</kbd> + <kbd>I</kbd>                                            |
| **Terminal — <kbd>⌃</kbd> + <kbd>\`</kbd>**                       |                                             |                                                                        |
| `com.todesktop.230313mzl4w4u92`                                   | <kbd>⌃</kbd> + <kbd>\`</kbd>                | <kbd>⌘</kbd> + <kbd>J</kbd>                                            |
| `com.anthropic.claudefordesktop`                                  | <kbd>⌃</kbd> + <kbd>\`</kbd>                | <kbd>⌘</kbd> + <kbd>J</kbd>                                            |
| **New AI chat — <kbd>⌘</kbd> + <kbd>J</kbd>**                     |                                             |                                                                        |
| `com.anthropic.claudefordesktop`                                  | <kbd>⌘</kbd> + <kbd>J</kbd>                 | <kbd>⌘</kbd> + <kbd>N</kbd>                                            |
| `com.openai.codex`                                                | <kbd>⌘</kbd> + <kbd>J</kbd>                 | <kbd>⌘</kbd> + <kbd>N</kbd>                                            |
| **Copy link / path — <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>,</kbd>** |                                             |                                                                        |
| `com.apple.finder`                                                | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>,</kbd>  | <kbd>⌥</kbd> + <kbd>⌘</kbd> + <kbd>C</kbd>                             |
| `notion.id`                                                       | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>,</kbd>  | <kbd>⌘</kbd> + <kbd>L</kbd>                                            |
| `com.google.Chrome`                                               | <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>,</kbd>  | <kbd>⌘</kbd> + <kbd>L</kbd>, <kbd>⌘</kbd> + <kbd>C</kbd>, <kbd>⎋</kbd> |
