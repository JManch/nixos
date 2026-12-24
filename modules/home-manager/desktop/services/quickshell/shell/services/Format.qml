pragma Singleton

import Quickshell

Singleton {
    // For things that count up or down, such as 4:05
    function timer(seconds: int): string {
        return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
    }

    // Only as precise as necessary, such as 45s, 12m or 1h 5m
    function duration(seconds: real): string {
        const minutes = Math.floor(seconds / 60);
        return seconds < 60 ? `${Math.floor(seconds)}s` : minutes < 60 ? `${minutes}m` : `${Math.floor(minutes / 60)}h ${minutes % 60}m`;
    }
}
