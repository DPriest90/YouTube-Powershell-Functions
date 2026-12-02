function Start-YouTubeChannelMonitor {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Creator,

        [int]$IntervalMinutes = 60
    )

    $ApiKey = "add your own API key here (specifically the YouTube V3 API)"

    # Add Win32 API helper for bringing the terminal window to the front
    Add-Type -TypeDefinition @"
    using System;
    using System.Runtime.InteropServices;
    public class Win32Focus {
        [DllImport("user32.dll")]
        public static extern bool SetForegroundWindow(IntPtr hWnd);
        [DllImport("user32.dll")]
        public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    }
"@ -ErrorAction SilentlyContinue

    Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] Initializing monitor for $Creator..." -ForegroundColor Cyan

    try {
        # Step 1: Resolve Channel ID and Uploads Playlist ID (Cost: 1 unit - done once)
        $cleanCreator = $Creator.TrimStart('@')
        $channelUri = "https://www.googleapis.com/youtube/v3/channels?part=contentDetails,snippet&forHandle=$cleanCreator&key=$ApiKey"
        $channelRes = Invoke-RestMethod -Uri $channelUri -Method Get

        if (-not $channelRes.items) {
            # Fallback to search if handle lookup fails (Cost: 100 units - one-time)
            $searchUri = "https://www.googleapis.com/youtube/v3/search?part=snippet&q=$([System.Web.HttpUtility]::UrlEncode($Creator))&type=channel&maxResults=1&key=$ApiKey"
            $searchRes = Invoke-RestMethod -Uri $searchUri -Method Get
            if (-not $searchRes.items) { Write-Error "Channel '$Creator' not found."; return }
            
            $channelId = $searchRes.items[0].id.channelId
            $channelTitle = $searchRes.items[0].snippet.title
            $detailUri = "https://www.googleapis.com/youtube/v3/channels?part=contentDetails&id=$channelId&key=$ApiKey"
            $detailRes = Invoke-RestMethod -Uri $detailUri -Method Get
            $playlistId = $detailRes.items[0].contentDetails.relatedPlaylists.uploads
        } else {
            $channelTitle = $channelRes.items[0].snippet.title
            $playlistId = $channelRes.items[0].contentDetails.relatedPlaylists.uploads
        }

        Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] Monitoring '$channelTitle' (Uploads Playlist: $playlistId). Checking every $IntervalMinutes minutes..." -ForegroundColor Green

        # Get the initial latest video ID so we don't trigger on historical videos immediately
        $playlistUri = "https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&playlistId=$playlistId&maxResults=1&key=$ApiKey"
        $initialRes = Invoke-RestMethod -Uri $playlistUri -Method Get
        $lastSeenVideoId = $initialRes.items[0].snippet.resourceId.videoId
        $lastSeenTitle = $initialRes.items[0].snippet.title

        Write-Host "Current latest video: '$lastSeenTitle' ($lastSeenVideoId). Entering monitor loop..." -ForegroundColor Gray

        # Step 2: The Polling Loop (Cost: 1 unit per check)
        while ($true) {
            Start-Sleep -Seconds ($IntervalMinutes * 60)
            
            $checkTime = Get-Date
            Write-Host "[$($checkTime.ToString('HH:mm:ss'))] Checking $channelTitle for new uploads..." -ForegroundColor DarkCyan

            try {
                $checkRes = Invoke-RestMethod -Uri $playlistUri -Method Get
                $latestVideo = $checkRes.items[0]
                $videoId = $latestVideo.snippet.resourceId.videoId
                $videoTitle = $latestVideo.snippet.title
                $publishedAt = [datetime]$latestVideo.snippet.publishedAt

                # Check if it's a new video ID AND published within the last 70 minutes (buffer for hourly checks)
                if ($videoId -ne $lastSeenVideoId -and $publishedAt -ge $checkTime.AddMinutes(-70)) {
                    $lastSeenVideoId = $videoId
                    
                    Write-Host "`n[ALERT] NEW VIDEO DETECTED FROM $channelTitle!" -ForegroundColor Yellow -BackgroundColor Red
                    Write-Host "Title: $videoTitle" -ForegroundColor White
                    Write-Host "URL:   https://www.youtube.com/watch?v=$videoId`n" -ForegroundColor Cyan

                    # Bring Terminal to Foreground
                    $hwnd = (Get-Process -Id $PID).MainWindowHandle
                    if ($hwnd -ne [IntPtr]::Zero) {
                        [Win32Focus]::ShowWindow($hwnd, 9)   # SW_RESTORE
                        [Win32Focus]::SetForegroundWindow($hwnd)
                    }
                    [Console]::Beep(1000, 300) # Audio chime
                } else {
                    Write-Host "No new uploads found." -ForegroundColor DarkGray
                }
            }
            catch {
                Write-Warning "API check failed during loop: $_"
            }
        }
    }
    catch {
        Write-Error "Failed to initialize channel monitor: $_"
    }
}
function Get-LatestVideo {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Creator
    )

    Add-Type -AssemblyName System.Web

    # Automatically applied API key
     $ApiKey = "add your own API key here (specifically the YouTube V3 API)"

    # Step 1: Search for the channel to get its Channel ID
    $encodedCreator = [System.Web.HttpUtility]::UrlEncode($Creator)
    $channelSearchUri = "https://www.googleapis.com/youtube/v3/search?part=snippet&q=$encodedCreator&type=channel&maxResults=1&key=$ApiKey"

    try {
        Write-Host "Searching for channel: $Creator..." -ForegroundColor Cyan
        $channelResponse = Invoke-RestMethod -Uri $channelSearchUri -Method Get
        
        if (-not $channelResponse.items) {
            Write-Warning "No channel found matching '$Creator'."
            return
        }

        $channelId = $channelResponse.items[0].id.channelId
        $channelTitle = $channelResponse.items[0].snippet.title
        Write-Host "Found channel: $channelTitle ($channelId)" -ForegroundColor Green

        # Step 2: Query videos from this specific channel sorted by date (newest first)
        $videoSearchUri = "https://www.googleapis.com/youtube/v3/search?part=snippet&channelId=$channelId&order=date&type=video&maxResults=1&key=$ApiKey"
        $videoResponse = Invoke-RestMethod -Uri $videoSearchUri -Method Get

        if (-not $videoResponse.items) {
            Write-Warning "No videos found for channel '$channelTitle'."
            return
        }

        $video = $videoResponse.items[0]
        $videoUrl = "https://www.youtube.com/watch?v=$($video.id.videoId)"

        # Step 3: Build and output the custom object
        $result = [PSCustomObject]@{
            Channel     = $channelTitle
            Title       = $video.snippet.title
            PublishedAt = [datetime]$video.snippet.publishedAt
            VideoId     = $video.id.videoId
            Url         = $videoUrl
            Description = $video.snippet.description
        }

        $result

        # Step 4: Prompt user and open in default browser if 'y' or 'Y'
        $openVideo = Read-Host "Would you like to open this video? [Y]es, [N]o"

        if ($openVideo.Trim() -eq "y") {
            Start-Process $videoUrl
        }
    }
    catch {
        Write-Error "Failed to retrieve data from YouTube API: $_"
    }
}
