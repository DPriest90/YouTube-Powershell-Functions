# YouTube PowerShell Utilities

Two PowerShell functions built around the YouTube Data API v3 for polling a creator's uploads for new videos and fetching a channel's most recent upload on demand.

## Functions

### `Start-YouTubeChannelMonitor`
Continuously monitors a YouTube creator for new uploads on a set interval.

* **Parameters:**
  * `-Creator` (Mandatory, `string`): Channel handle (with or without `@`) or channel name.
  * `-IntervalMinutes` (`int`, default `60`): Polling interval in minutes.
* **How it works:**
  * Resolves the channel's uploads playlist ID via `channels?forHandle=...` first (1 quota unit), falling back to `search` (100 quota units) if needed.
  * Captures the current latest video ID on startup so older uploads do not trigger false alerts.
  * Polls the uploads playlist every `$IntervalMinutes` and triggers an alert if a new video ID appears with a `publishedAt` timestamp within the last 70 minutes.
  * Prints the video title and watch URL, attempts to restore and focus the terminal window using Win32 `ShowWindow` and `SetForegroundWindow`, and plays a console beep.

### `Get-LatestVideo`
Finds a YouTube channel and returns details for its most recent video, with an option to open it in your default browser.

* **Parameters:**
  * `-Creator` (Mandatory, `string`): Channel name or search query.
* **How it works:**
  * Searches for a matching channel via the YouTube Data API v3, then queries that channel's newest video ordered by date.
  * Outputs a `PSCustomObject` containing `Channel`, `Title`, `PublishedAt`, `VideoId`, `Url`, and `Description`.
  * Prompts whether to open the video URL in the default browser (`Start-Process`).

## Setup

1. Get a **YouTube Data API v3** key from Google Cloud Console.
2. Replace `"add your own API key here (specifically the YouTube V3 API)"` in both functions with your own API key (or adapt them to load your key from a local config or environment variable).
3. Dot-source the `.ps1` file in your session or add the functions to your PowerShell profile:

   ```powershell
   . \Microsoft.PowerShell_profile.ps1




Examples
# Monitor a creator every 30 minutes
Start-YouTubeChannelMonitor -Creator "@ExampleCreator" -IntervalMinutes 30

# Fetch the latest video from a creator
Get-LatestVideo -Creator "Example Creator"
