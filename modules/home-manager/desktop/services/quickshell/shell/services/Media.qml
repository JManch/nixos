pragma Singleton

import Quickshell
import Quickshell.Services.Mpris

Singleton {
    // Prefer whatever is playing
    readonly property MprisPlayer player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
}
