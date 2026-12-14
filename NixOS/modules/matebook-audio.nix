{ config, lib, pkgs, ... }:
let
  cfg = config.hardware.huaweiMatebook14sAudio;
  scripts = pkgs.runCommand "matebook-audio-scripts" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
    mkdir -p "$out/bin"
    cp ${../scripts/matebook-audio}/*.sh "$out/bin/"
    chmod +x "$out/bin/"*.sh
    patchShebangs "$out/bin"
    for script in fix.sh monitor-jack.sh monitor-runtime.sh; do
      wrapProgram "$out/bin/$script" --prefix PATH : ${lib.makeBinPath [ pkgs.bash pkgs.coreutils pkgs.util-linux pkgs.alsa-tools pkgs.alsa-utils pkgs.gnugrep pkgs.gnused ]}
    done
  '';
  serviceConfig = {
    Type = "simple";
    Restart = "on-failure";
    RestartSec = "5s";
    KillMode = "control-group";
  };
in
{
  options.hardware.huaweiMatebook14sAudio.enable = lib.mkEnableOption "Huawei MateBook 14s Conexant SN6140 audio fix";
  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ pkgs.alsa-tools pkgs.alsa-utils ];
    systemd.tmpfiles.rules = [ "d /run/matebook-audio 0750 root root -" ];
    systemd.services.matebook-14s-audio-fix = {
      description = "Maintain Huawei MateBook 14s speaker and AUX routing";
      wantedBy = [ "multi-user.target" ];
      after = [ "sound.target" "systemd-udev-settle.service" ];
      unitConfig = { StartLimitIntervalSec = 60; StartLimitBurst = 5; };
      serviceConfig = serviceConfig // { ExecStart = "${scripts}/bin/monitor-jack.sh"; };
    };
    systemd.services.matebook-14s-audio-runtime = {
      description = "Restore Huawei MateBook 14s audio after runtime resume";
      wantedBy = [ "multi-user.target" ];
      after = [ "sound.target" "systemd-udev-settle.service" ];
      unitConfig = { StartLimitIntervalSec = 60; StartLimitBurst = 5; };
      serviceConfig = serviceConfig // {
        ExecStart = "${scripts}/bin/monitor-runtime.sh";
        ExecStopPost = "${scripts}/bin/monitor-runtime.sh --cleanup";
      };
    };
    powerManagement.resumeCommands = "${scripts}/bin/fix.sh";
  };
}
