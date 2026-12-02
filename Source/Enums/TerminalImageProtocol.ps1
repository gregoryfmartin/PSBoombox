using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# TERMINAL IMAGE PROTOCOL
#
# IDENTIFIES THE GRAPHICS RENDERING PROTOCOL FOR ALBUM ARTWORK DISPLAY.
#
###############################################################################

Enum TerminalImageProtocol {
    HalfBlock
    Sixel
    KittyGraphics
}
