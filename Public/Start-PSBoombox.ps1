using namespace System
using namespace System.IO
using namespace System.Management.Automation

Set-StrictMode -Version Latest





<#
.SYNOPSIS
Starts the PSBoombox text-based media player.

.DESCRIPTION
Launches PSBoombox in the terminal. By default, uses the current working
directory (CWD) and automatically adds any supported media files found in CWD
to the playlist (starting empty if none are present). Optionally loads a
playlist file (.m3u, .m3u8, .pls, or .wpl) via -Playlist.

.PARAMETER Path
Optional starting directory path. Defaults to the current working directory.

.PARAMETER Playlist
Optional path to a playlist file (.m3u, .m3u8, .pls, or .wpl) to load at startup.

.PARAMETER Theme
Optional theme name (built-in Gogh preset or 'PSBoombox Default') or path to a custom Gogh-format .json theme file.

.PARAMETER Ascii
Forces ASCII-only UI glyphs (for minimal or headless terminals lacking Unicode box/symbol support). Automatically enabled on headless Linux/POSIX virtual consoles (TERM=linux, vt100, dumb, or non-UTF-8 locales).

.EXAMPLE
Start-PSBoombox

.EXAMPLE
Start-PSBoombox -Path 'C:\Music'

.EXAMPLE
Start-PSBoombox -Playlist '.\Favorites.m3u8'

.EXAMPLE
Start-PSBoombox -Theme 'Catppuccin Latte'
#>
Function Start-PSBoombox {
    [CmdletBinding()]
    Param(
        [String]$Path = '',
        [String]$Playlist = '',
        [String]$Theme = '',
        [Switch]$Ascii
    )

    [String]$ResolvedStartPath = ''

    If($Path.Trim().Length -GT 0) {
        Try {
            $ResolvedStartPath = Resolve-FileSystemPath $Path '' $PSCmdlet.SessionState.Path
        } Catch {
            $ResolvedStartPath = $Path.Trim()
        }
    } Else {
        $ResolvedStartPath = Get-FileSystemLocation $PSCmdlet.SessionState.Path
    }

    [String]$ResolvedPlaylistPath = ''

    If($Playlist.Trim().Length -GT 0) {
        Try {
            $ResolvedPlaylistPath = Resolve-FileSystemPath $Playlist '' $PSCmdlet.SessionState.Path
        } Catch {
            $ResolvedPlaylistPath = $Playlist.Trim()
        }
    }

    [String]$ResolvedTheme = ''

    If($Theme.Trim().Length -GT 0) {
        [String]$TrimmedTheme = $Theme.Trim()
        [String]$PathProbe    = ''

        Try {
            $PathProbe = Resolve-FileSystemPath $TrimmedTheme '' $PSCmdlet.SessionState.Path
        } Catch {
            $PathProbe = ''
        }

        If(($PathProbe.Length -GT 0) -AND (([File]::Exists($PathProbe) -EQ $true) -OR ($TrimmedTheme.EndsWith('.json', [StringComparison]::OrdinalIgnoreCase) -EQ $true))) {
            $ResolvedTheme = $PathProbe
        } Else {
            $ResolvedTheme = $TrimmedTheme
        }
    }

    Try {
        [BoomboxCore]$Core = [BoomboxCore]::new($ResolvedStartPath, $ResolvedPlaylistPath, $ResolvedTheme, [Boolean]$Ascii)
        $Core.Run()
    } Catch {
        # SILENCE UNHANDLED LAUNCH EXCEPTIONS TO PROTECT TERMINAL OUTPUT
    }
}
