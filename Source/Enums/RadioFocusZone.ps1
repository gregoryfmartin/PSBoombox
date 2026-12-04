using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# RADIO FOCUS ZONE
#
# IDENTIFIES WHICH PANEL HAS KEYBOARD FOCUS IN THE RADIO MODE SCREEN.
#
###############################################################################

Enum RadioFocusZone {
    PlaybackControls
    BroadcastInfo
    Playlist
    Equalizer
}