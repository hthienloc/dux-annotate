.pragma library

const PresetOrder = [
    "adaptive",
    "classic",
    "nord",
    "dracula",
    "gruvbox",
    "catppuccin",
    "everforest",
    "rosePine",
    "kanagawaWl",
    "tokyoNight",
    "synthwaveElectric",
    "dankViolet",
    "custom"
];

const PresetLabels = {
    "adaptive": "Adaptive",
    "classic": "Classic (Tailwind)",
    "nord": "Nord",
    "dracula": "Dracula",
    "gruvbox": "Gruvbox Material",
    "catppuccin": "Catppuccin",
    "everforest": "Everforest",
    "rosePine": "Rosé Pine",
    "kanagawaWl": "Kanagawa",
    "tokyoNight": "Tokyo Night",
    "synthwaveElectric": "Synthwave Electric",
    "dankViolet": "Dank Violet",
    "custom": "Custom"
};

const DefaultCustomSlots = ["#FF5252", "#FFAB40", "#FFD740", "#69F0AE", "#40C4FF", "#E040FB", "#FFFFFF", "#000000"];

const QuickColors = ["#ff5252", "#ff9800", "#ffd600", "#4caf50", "#2196f3", "#9c27b0", "#000000", "#ffffff"];

const Palettes = {
    "classic": ["#ef4444", "#f97316", "#eab308", "#22c55e", "#3b82f6", "#a855f7", "#ffffff", "#000000"],
    "nord": {
        "dark": ["#bf616a", "#d08770", "#ebcb8b", "#a3be8c", "#88c0d0", "#b48ead", "#eceff4", "#2e3440"],
        "light": ["#bf616a", "#d08770", "#ebcb8b", "#a3be8c", "#5e81ac", "#b48ead", "#2e3440", "#eceff4"]
    },
    "dracula": {
        "dark": ["#ff5555", "#ffb86c", "#f1fa8c", "#50fa7b", "#8be9fd", "#bd93f9", "#f8f8f2", "#282a36"],
        "light": ["#d73a49", "#e36209", "#b08800", "#22863a", "#0366d6", "#6f42c1", "#24292e", "#ffffff"]
    },
    "gruvbox": {
        "dark": ["#fb4934", "#fe8019", "#fabd2f", "#b8bb26", "#83a598", "#d3869b", "#ebdbb2", "#282828"],
        "light": ["#9d0006", "#af3a03", "#b57614", "#79740e", "#076678", "#8f3f71", "#3c3836", "#fbf1c7"]
    },
    "catppuccin": {
        "mocha": ["#f38ba8", "#fab387", "#f9e2af", "#a6e3a1", "#89b4fa", "#cba6f7", "#cdd6f4", "#1e1e2e"],
        "macchiato": ["#ed8796", "#f5a97f", "#eed49f", "#a6da95", "#8aadf4", "#c6a0f6", "#cad3f5", "#24273a"],
        "frappe": ["#e78284", "#ef9f76", "#e5c890", "#a6d189", "#8caaee", "#ca9ee6", "#c6d0f5", "#303446"],
        "latte": ["#d20f39", "#fe640b", "#df8e1d", "#40a02b", "#1e66f5", "#8839ef", "#4c4f69", "#eff1f5"]
    },
    "everforest": {
        "dark": ["#e67e80", "#e69875", "#dbbc7f", "#a7c080", "#7fbbb3", "#d699b6", "#d3c6aa", "#2d353b"],
        "light": ["#f85552", "#f57d26", "#dfa000", "#8da101", "#35a77c", "#df69ba", "#5c6a72", "#fdf6e3"]
    },
    "rosePine": {
        "dark": ["#eb6f92", "#f6c177", "#ea9a97", "#31748f", "#9ccfd8", "#c4a7e7", "#e0def4", "#191724"],
        "light": ["#b4637a", "#ea9d34", "#d7827e", "#286983", "#56949f", "#907aa9", "#575279", "#faf4ed"]
    },
    "kanagawaWl": {
        "dark": ["#e46876", "#ffa066", "#e6c384", "#98bb6c", "#7e9cd8", "#957fb8", "#dcd7ba", "#1f1f28"],
        "light": ["#c84053", "#cc6d00", "#77713f", "#6f894e", "#4d699b", "#624c83", "#545464", "#f2ecbc"]
    },
    "tokyoNight": {
        "dark": ["#f7768e", "#ff9e64", "#e0af68", "#9ece6a", "#7aa2f7", "#bb9af7", "#c0caf5", "#1a1b26"],
        "light": ["#8c4351", "#965027", "#8f5e15", "#485e30", "#34548a", "#5a4a78", "#343b58", "#d5d6db"]
    },
    "synthwaveElectric": {
        "dark": ["#ff4d94", "#ff8a3d", "#fede5d", "#36f9f6", "#00b4ff", "#b86bff", "#f0e6ff", "#1a1026"],
        "light": ["#d62872", "#d95f18", "#a88300", "#008f8c", "#0069c0", "#7a33d4", "#2a1640", "#fff5fb"]
    },
    "dankViolet": {
        "dark": ["#ff6b8b", "#ffb067", "#f6d76b", "#6be3a6", "#7cb2ff", "#b98aff", "#efe9ff", "#1e162e"],
        "light": ["#c93c61", "#cc6e1c", "#9e7c00", "#228c5c", "#3566c9", "#7b46d1", "#2c2042", "#faf7ff"]
    }
};

function isRegistryPalette(preset) {
    return preset !== "adaptive" && preset !== "classic" && preset !== "catppuccin" && preset !== "custom";
}

function resolvePalette(preset, registryVariant, catppuccinVariant, customSlots, primaryHex) {
    if (preset === "adaptive") {
        const p = primaryHex || "#D0BCFF";
        return [p, "#FF5252", "#FFAB40", "#FFD740", "#69F0AE", "#40C4FF", "#FFFFFF", "#000000"];
    }
    if (preset === "custom") {
        if (Array.isArray(customSlots) && customSlots.length === 8)
            return customSlots.slice();
        return DefaultCustomSlots.slice();
    }
    if (preset === "classic")
        return Palettes.classic.slice();
    if (preset === "catppuccin") {
        const flavor = catppuccinVariant || "mocha";
        return (Palettes.catppuccin[flavor] || Palettes.catppuccin.mocha).slice();
    }
    const entry = Palettes[preset];
    if (!entry)
        return DefaultCustomSlots.slice();
    const v = registryVariant === "light" ? "light" : "dark";
    return (entry[v] || entry.dark).slice();
}
