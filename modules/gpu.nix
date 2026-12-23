{ config, lib, pkgs, ... }:

let
  cfg = config.myHardware.gpu;
in
{
  options.myHardware.gpu = {
    type = lib.mkOption {
      type = lib.types.enum [ "intel" "nvidia" "hybrid-intel-nvidia" "amd" "none" ];
      default = "none";
      description = "Tipo de GPU da máquina: 'intel', 'nvidia', 'hybrid-intel-nvidia', 'amd', ou 'none'";
    };
    nvidia = {
      enableContainerToolkit = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Habilitar Nvidia Container Toolkit (CDI) para Docker quando a GPU Nvidia estiver ativa";
      };
      open = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Usar módulo de kernel open-source da NVIDIA";
      };
    };
    aqDrmDevices = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = if (cfg.type == "nvidia" || cfg.type == "hybrid-intel-nvidia") then "/dev/dri/nvidia-card:/dev/dri/amd-card" else null;
      description = "Ordem de prioridade de GPUs para Aquamarine/Hyprland (AQ_DRM_DEVICES)";
    };
  };

  config = lib.mkMerge [
    # Aceleração gráfica base
    {
      hardware.graphics = {
        enable = true;
        enable32Bit = true;
      };

      # Symlinks previsíveis e sem ':' para GPUs (evita conflito de parsing no Aquamarine/Hyprland)
      services.udev.extraRules = ''
        KERNEL=="card*", SUBSYSTEM=="drm", ATTRS{vendor}=="0x10de", SYMLINK+="dri/nvidia-card"
        KERNEL=="card*", SUBSYSTEM=="drm", ATTRS{vendor}=="0x1002", SYMLINK+="dri/amd-card"
        KERNEL=="card*", SUBSYSTEM=="drm", ATTRS{vendor}=="0x8086", SYMLINK+="dri/intel-card"
      '';
    }

    # Configuração Intel
    (lib.mkIf (cfg.type == "intel" || cfg.type == "hybrid-intel-nvidia") {
      hardware.graphics.extraPackages = with pkgs; [
        intel-media-driver
        vpl-gpu-rt
      ];
    })

    # Configuração NVIDIA
    (lib.mkIf (cfg.type == "nvidia" || cfg.type == "hybrid-intel-nvidia") {
      services.xserver.videoDrivers = [ "nvidia" ];

      hardware.nvidia = {
        modesetting.enable = true;
        powerManagement.enable = false;
        powerManagement.finegrained = false;
        open = cfg.nvidia.open;
        nvidiaSettings = true;
        package = config.boot.kernelPackages.nvidiaPackages.stable;
      };

      hardware.nvidia-container-toolkit.enable = cfg.nvidia.enableContainerToolkit;

      # Evita falha no switch-to-configuration durante atualização do driver NVIDIA.
      # O módulo do kernel ativo rejeita chamadas NVML da nova biblioteca ('Driver/library version mismatch').
      # O serviço roda normalmente no boot seguinte quando o novo módulo do kernel é carregado.
      systemd.services.nvidia-container-toolkit-cdi-generator = lib.mkIf cfg.nvidia.enableContainerToolkit {
        restartIfChanged = false;
        stopIfChanged = false;
      };

      # O módulo registra os dispositivos NVIDIA; este helper privilegiado cria
      # os nós /dev/nvidia* necessários para CUDA e nvidia-smi.
      environment.systemPackages = [ pkgs.nvidia-modprobe ];
      security.wrappers.nvidia-modprobe = {
        source = "${pkgs.nvidia-modprobe}/bin/nvidia-modprobe";
        owner = "root";
        group = "root";
        setuid = true;
      };

      # O wrapper é útil para ferramentas em sessão gráfica, mas a criação dos
      # nós precisa ocorrer como root logo após os módulos do kernel carregarem.
      systemd.services.nvidia-device-nodes = {
        description = "Criar nós de dispositivo da NVIDIA";
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-modules-load.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.nvidia-modprobe}/bin/nvidia-modprobe -u -c=0";
        };
      };

      environment.sessionVariables = {
        LIBVA_DRIVER_NAME = "nvidia";
        __GLX_VENDOR_LIBRARY_NAME = "nvidia";
        NVD_BACKEND = "direct";
        # O Qt Multimedia decodifica por NVDEC/CUDA em vez de VA-API: no nvidia-vaapi-driver o
        # vaSyncSurface pode esperar para sempre e congelar o app inteiro (ex.: o Caelestia com
        # wallpaper em vídeo). https://github.com/elFarto/nvidia-vaapi-driver/issues/468
        QT_FFMPEG_DECODING_HW_DEVICE_TYPES = "cuda";
      };
    })

    # Configuração AMD
    (lib.mkIf (cfg.type == "amd") {
      services.xserver.videoDrivers = [ "amdgpu" ];
      hardware.graphics.extraPackages = with pkgs; [
        amdvlk
      ];
      hardware.graphics.extraPackages32 = with pkgs; [
        driversi686Linux.amdvlk
      ];
    })

    # Prioridade de GPUs para Aquamarine/Hyprland
    (lib.mkIf (cfg.aqDrmDevices != null) {
      environment.sessionVariables = {
        AQ_DRM_DEVICES = cfg.aqDrmDevices;
      };
    })
  ];
}
