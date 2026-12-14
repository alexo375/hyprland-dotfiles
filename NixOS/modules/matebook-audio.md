# Huawei MateBook 14s audio fix

`matebook-audio.nix` maintains the verified Conexant SN6140 GPIO and output
selector settings. It checks the Huawei DMI values and codec vendor/subsystem
IDs before touching hardware, then derives the ALSA card and codec numbers from
`/proc/asound`. GPIO direction, mask, and data are updated by bit 1 only;
unrelated GPIO bits are retained. Selector and EAPD values are read with their
GET verbs, written only when needed, and read back for verification.

The system service synchronizes the AUX state at startup and on the target
card's `Headphone Jack` CARD events. A flock serializes these operations with
the resume hook, which reapplies settings after suspend. ALSA control events do
not guarantee detection of every codec reset caused by runtime power
management; the resume hook covers system resume, but there is no global power
management override. The module defaults to disabled and is enabled in
`configuration.nix`; set `hardware.huaweiMatebook14sAudio.enable = false;` to
disable it.
