# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{ config, pkgs-stable, pkgs-unstable, inputs, ... }:

# Must set this ip as .env
let
  httpProxy = "http://127.0.0.1:10808";

  python-packages = pkgs-stable.python3.withPackages (
    ps:
      with ps; [
        requests
      ]
  );
in
{

  imports =
    [
      ./hardware-configuration.nix
      inputs.hyprland.nixosModules.default
      ./noctalia.nix # desktop shell: bar, notifications, launcher, lock, idle, polkit
      ./greeter.nix # greetd + Noctalia Greeter login screen
      ./mpv.nix # video player (VA-API on the iGPU)
      ./igpu-apps.nix # GTK4 apps kept off the dGPU (pavucontrol, satty)
      ./audio-switch.nix # new USB/Bluetooth audio device becomes the output; unplug falls back to the previous one
    ];

  boot = {
    # kernelPackages = pkgs-stable.linuxPackages_zen; # zen Kernel
    # kernelPackages = pkgs-stable.linuxPackages_latest; # Kernel 
    kernelPackages = pkgs-stable.linuxPackages_6_18; # Kernel 

    kernelParams = [
      "systemd.mask=systemd-vconsole-setup.service"
      "systemd.mask=dev-tpmrm0.device" #this is to mask that stupid 1.5 mins systemd bug
      "nowatchdog"
      "modprobe.blacklist=iTCO_wdt" #watchdog for Intel
      # nvidia-drm modeset/fbdev and NVreg_PreserveVideoMemoryAllocations are
      # already set by hardware.nvidia.{modesetting,powerManagement}.enable.
      "mem_sleep_default=deep"
      "iwlwifi.power_save=0"
      "module_blacklist=mei_wdt"
 	  ];

    kernel.sysctl = {
      "vm.swappiness" = 10;
    };

    # Blacklist nouveau to avoid conflicts
    blacklistedKernelModules = [ "nouveau" ];

    # This is for OBS Virtual Cam Support
    kernelModules = [ "v4l2loopback" "snd_hda_intel" "vboxdrv" "hid_apple" ];
    extraModprobeConfig = ''
        options hid_apple fnmode=2
        options snd_hda_intel power_save=0
    '';
    extraModulePackages = [ config.boot.kernelPackages.v4l2loopback ];
    
    initrd = { 
      availableKernelModules = [ "xhci_pci" "ahci" "nvme" "usb_storage" "usbhid" "sd_mod" ];
      kernelModules = [ ];
    };

    # Needed For Some Steam Games
    #kernel.sysctl = {
    #  "vm.max_map_count" = 2147483642;
    #};

    ## BOOT LOADERS: NOTE USE ONLY 1. either systemd or grub  
    # Bootloader SystemD
    loader.systemd-boot.enable = true;
    loader.systemd-boot.editor = false;
    loader.systemd-boot.configurationLimit = 10;
  
    loader.efi = {
	    efiSysMountPoint = "/boot"; #this is if you have separate /efi partition
	    canTouchEfiVariables = true;
	  };

    loader.timeout = 5;    
  			
    ## -end of BOOTLOADERS----- ##
  
    # Make /tmp a tmpfs
    tmp.useTmpfs = false;
    
    # Appimage Support
    binfmt.registrations.appimage = {
      wrapInterpreterInShell = false;
      interpreter = "${pkgs-stable.appimage-run}/bin/appimage-run";
      recognitionType = "magic";
      offset = 0;
      mask = ''\xff\xff\xff\xff\x00\x00\x00\x00\xff\xff\xff'';
      magicOrExtension = ''\x7fELF....AI\x02'';
      };

    supportedFilesystems = ["ntfs"];

    plymouth.enable = true;
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs-stable; [
      mesa
      libglvnd
      intel-media-driver
      nvidia-vaapi-driver
      libvdpau-va-gl
      libva
      libva-utils
      libva-vdpau-driver
      libvdpau
      vdpauinfo
      vulkan-loader
      vulkan-tools
    ];
  };

    
  hardware.nvidia = {
    # Modesetting is required.
    modesetting.enable = true;
    
    # Nvidia power management. Experimental, and can cause sleep/suspend to fail.
    powerManagement.enable = true;

    # Defaults to true on 595+ open modules; the kernel-notifier path leaves the
    # GPU stuck (NV_ERR_GPU_NOT_FULL_POWER) after hybrid-sleep and every later
    # suspend fails. Use the nvidia-suspend/resume/hibernate services instead.
    powerManagement.kernelSuspendNotifier = false;

    # Fine-grained power management. Turns off GPU when not in use.
    # Experimental and only works on modern Nvidia GPUs (Turing or newer).
    powerManagement.finegrained = true;

    #dynamicBoost.enable = true; # Dynamic Boost

    nvidiaPersistenced = false;

    # Use the NVidia open source kernel module (not to be confused with the
    # independent third-party "nouveau" open source driver).
    # Support is limited to the Turing and later architectures. Full list of
    # supported GPUs is at:
    # https://github.com/NVIDIA/open-gpu-kernel-modules#compatible-gpus
    # Only available from driver 515.43.04+
    # Currently alpha-quality/buggy, so false is currently the recommended setting.
    open = true;
    
    # Enable the Nvidia settings menu,
    # accessible via `nvidia-settings`.
    
    nvidiaSettings = true;
    
    # Optionally, you may need to select the appropriate driver version for your specific GPU.
    package = config.boot.kernelPackages.nvidiaPackages.stable;
    # package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
    #   version = "555.58.02";
    #   sha256_64bit = "sha256-xctt4TPRlOJ6r5S54h5W6PT6/3Zy2R4ASNFPu8TSHKM=";
    #   sha256_aarch64 = "sha256-xctt4TPRlOJ6r5S54h5W6PT6/3Zy2R4ASNFPu8TSHKM=";
    #   openSha256 = "sha256-ZpuVZybW6CFN/gz9rx+UJvQ715FZnAOYfHn5jt5Z2C8=";
    #   settingsSha256 = "sha256-ZpuVZybW6CFN/gz9rx+UJvQ715FZnAOYfHn5jt5Z2C8=";
    #   persistencedSha256 = lib.fakeSha256;
    # };
  };

  hardware.nvidia.prime = {
    offload = {
      enable = true;
      enableOffloadCmd = true;
    };
    # Make sure to use the correct Bus ID values for your system!
    intelBusId = "PCI:0:2:0";
    nvidiaBusId = "PCI:1:0:0";
  };

  time.timeZone = "Asia/Tehran";
  time.hardwareClockInLocalTime = false;

  # Use the systemd-boot EFI boot loader.
  # boot.loader.systemd-boot.enable = true;
  # boot.loader.efi.canTouchEfiVariables = true;
  # boot.loader.efi.efiSysMountPoint = "/boot/efi";

  networking.hostName = "lowlevellover"; # Define your hostname.
  # # Pick only one of the below networking options.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.
  networking.networkmanager.enable = true;  # Easiest to use and most distros use this by default.

  fonts.packages = with pkgs-stable; [
    nerd-fonts.fira-code
    ibm-plex
    vazir-fonts # Vazirmatn v33.003
    lalezar-fonts # Lalezar (لاله‌زار)
    (stdenvNoCC.mkDerivation {
      pname = "dastkhat-fonts";
      version = "1.220";
      src = fetchzip {
        url = "https://github.com/dastyar-io/dastkhat-font/releases/download/v1.220/Dastkhat-v1.220.zip";
        stripRoot = false;
        hash = "sha256-R/7uFO94M+Mosf+M1SFUaozANl+ALWw8iz3B1ZlEweo=";
      };
      installPhase = ''
        runHook preInstall
        find . \( -path '*/Desktop/Static/Main/*.ttf' -o -path '*/Desktop/Static/FaNum/*.ttf' \) -exec install -m444 -Dt $out/share/fonts/truetype/dastkhat {} +
        runHook postInstall
      '';
    })
    (stdenvNoCC.mkDerivation {
      pname = "estedad-fonts";
      version = "8.5";
      src = fetchzip {
        url = "https://github.com/aminabedi68/Estedad/releases/download/8.5/Estedad-v8.5.zip";
        stripRoot = false;
        hash = "sha256-759YFmKMe6Oj4p0WYNomFJ6QjKmuTX02ARI1fRMPDME=";
      };
      installPhase = ''
        runHook preInstall
        find . -path '*/Statics/ttf/*.ttf' -exec install -m444 -Dt $out/share/fonts/truetype/estedad {} +
        runHook postInstall
      '';
    })
  ];

  users.extraGroups.vboxusers.members = [ "farzin" ];

  environment.systemPackages = (with pkgs-stable; [
    # System Packages
    btrfs-progs
    cpufrequtils
    fd
    glib
    ffmpeg
    gsettings-qt
    killall
    libappindicator
    libnotify
    openssl
    nano
    pciutils
    helix
    vim
    qt6.qtwayland
    libinput
    unrar
    ntfs3g
    bat
    git
    fish
    fzf
    starship
    dust
    brave
    vlc
    obs-studio
    cudatoolkit
    eza
    zoxide
    variety
    yazi
    cmake
    meson
    cpio
    asusctl
    supergfxctl
    pkg-config
    ninja
    udis86
    wayland-protocols
    wayland-scanner
    freeglut
    libdrm
    libGL
    stow
    gitui
    motrix
    docker-compose
    zathura
    vscode-fhs
    shadow
    bruno
    calibre
    dbeaver-bin
    libepoxy
    google-chrome
    obsidian
    ripgrep
    xclip
    nodejs
    kubectl
    krew
    mcron
    just
    typescript-language-server
    intelli-shell
    lldb
    entr
    cacert
    alacritty
    gnome-disk-utility
    nmap
    zeal
    proxychains-ng
    lutris
    wineWow64Packages.stable
    winetricks
    anki
    legcord
    typst
    pandoc
    texlive.combined.scheme-full
    boring
    inetutils
    nil
    nixd
    slack
    thunderbird
    libreoffice
    glabels-qt
    kdePackages.kdenlive
    gimp
    inkscape

    # VPN
    sing-box

    # Qt platform plugins
    qt5.qtwayland

    # For X11 support
    libx11
    libxcb
    libxcb-util
    libxrender

    # GStreamer
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base

    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-plugins-ugly
    gst_all_1.gst-libav

    gst_all_1.gst-vaapi
    fdk_aac

    # JetBrains
    jetbrains.idea

    # Kotlin / JVM (Java 25 LTS for Spring Boot 4 + Kotlin 2)
    openjdk25
    # nixpkgs' `gradle` is 8.14, which refuses to run on a Java 25 JVM.
    # Gradle 9 supports it, but its wrapper pins its own JDK, so point that
    # at 25 as well or the daemon comes up on an older runtime.
    (gradle_9.override { java = openjdk25; })
    kotlin
    kotlin-language-server

    # Hyprland
    btop
    brightnessctl # for brightness control
    loupe
    gnome-system-monitor
    grim
    gtk-engine-murrine #for gtk themes
    imagemagick 
    inxi
    jq
    kitty
    ghostty
    libsForQt5.qtstyleplugin-kvantum #kvantum
    nwg-look
    nvtopPackages.full	 
    playerctl
    kdePackages.qt6ct
    kdePackages.qtstyleplugin-kvantum #kvantum
    slurp
    awww
    unzip
    wl-clipboard
    xarchiver
    yt-dlp
    hyprcursor
    gh

    bluez
    bluez-tools
    
    # C
    gcc
    glibc
    clang
    clang-tools
    gdb
    gnumake
    valgrind

    # Rust
    rustup

    #Python
    uv
    ruff
    basedpyright
    python3Packages.debugpy

    # AI
    ollama-cuda

    ]) ++ [
  	  python-packages
  ] ++ (with pkgs-unstable; [
    code-cursor
    cursor-cli
    jujutsu
    zed-editor
    # Why: the claude wrapper exports LD_LIBRARY_PATH=<alsa-lib>, which every
    # child process inherits. Unstable's alsa-lib needs a newer glibc than the
    # system/FHS envs (e.g. Orca) provide, so pin it to the stable build.
    (claude-code.override { alsa-lib = pkgs-stable.alsa-lib; })
    codex
    antigravity-ide
    super-productivity
    telegram-desktop
    v2rayn
    fooyin
  ]);

  programs = {
    neovim = {
      enable = true;
      defaultEditor = true;
    };

    nix-ld.enable = true;
    # Needed by the headless Chrome that Remotion downloads into each project.
    nix-ld.libraries = with pkgs-stable; [
      nss
      nspr
      expat
    ];

    hyprland = {
      enable = true;
      xwayland.enable = true;
      package = inputs.hyprland.packages.${pkgs-stable.stdenv.hostPlatform.system}.hyprland;
      # From the dedicated xdg-desktop-portal-hyprland flake, which follows the
      # same hyprutils/hyprlang/hyprland-protocols as the Hyprland flake above.
      portalPackage = inputs.xdg-desktop-portal-hyprland.packages.${pkgs-stable.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland;
    };

    firefox.enable = true;
    fish.enable = true;
    git.enable = true;
    thunar.enable = true;
    thunar.plugins = with pkgs-stable; [
		  xfce4-exo
		  mousepad
		  thunar-archive-plugin
		  thunar-volman
		  tumbler
	  ];

    virt-manager.enable = true;

    # Opens TCP+UDP 53317 so Android devices can discover and send to this PC.
    localsend = {
      enable = true;
      package = pkgs-stable.localsend;
      openFirewall = true;
    };

    dconf.enable = true;
    seahorse.enable = true;
    fuse.userAllowOther = true;
    mtr.enable = true;
    gnupg.agent = {
      enable = true;
      enableSSHSupport = true;
    };

    command-not-found.enable = false;
    nix-index = {
      enable = true;
      enableBashIntegration = true; # or Zsh if you use that
    };
  };

  xdg.portal = {
    enable = true;
    wlr.enable = false;
    config = {
      common.default = "hyprland";
      hyprland = {
        default = [ "hyprland" ];
      };
    };
    # NOTE: this used to be pkgs-stable.xdg-desktop-portal-hyprland, i.e. the
    # nixos-26.05 build, while the compositor came from the Hyprland flake --
    # a version skew between the portal and the compositor it talks to.
    configPackages = [
      inputs.xdg-desktop-portal-hyprland.packages.${pkgs-stable.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland
    ];
  };
  
    networking.proxy.default = "${httpProxy}";
    networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain,::1";

  networking.extraHosts = ''
    127.0.0.1 kafka
    # 192.168.1.100 kafka-node-1
    # 192.168.1.101 kafka-node-2
  '';

  # networking.nameservers = [ "185.51.200.2" "178.22.122.100" ];
  # networking.networkmanager.insertNameservers = [ "185.51.200.2" "178.22.122.100" ];

  environment.variables = {
    http_proxy = "${httpProxy}";
    https_proxy = "${httpProxy}";
    all_proxy = "${httpProxy}";
    no_proxy = "127.0.0.1,localhost,internal.domain,::1";
    HTTP_PROXY = "${httpProxy}";
    HTTPS_PROXY = "${httpProxy}";
    ALL_PROXY = "${httpProxy}";
    NO_PROXY = "127.0.0.1,localhost,internal.domain,::1";
    EDITOR = "nvim";
    SSL_CERT_FILE = "${pkgs-stable.cacert}/etc/ssl/certs/ca-bundle.crt";
    CURL_CA_BUNDLE = "${pkgs-stable.cacert}/etc/ssl/certs/ca-bundle.crt";
    NIX_SSL_CERT_FILE = "${pkgs-stable.cacert}/etc/ssl/certs/ca-bundle.crt";
  };
   
  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  # Enable CUPS to print documents (with TSPL2 drivers for 4BARCODE 4B-3044TH).
  services.printing = {
    enable = true;
    drivers = with pkgs-stable; [
      cups-idprt-tspl
      rollo-printer
      (runCommand "4b-3044th-ppd" { nativeBuildInputs = [ python3 ]; } ''
        mkdir -p "$out/share/cups/model"
        python3 - "${cups-idprt-tspl}/share/cups/model/sp410.tspl.ppd" "$out/share/cups/model/4b-3044th-300dpi.ppd" <<'EOF'
        import sys
        src, dst = sys.argv[1], sys.argv[2]
        with open(src, "r", encoding="latin1") as f:
            text = f.read()
        # Keep *ShortNickName: "SL42" unchanged; raster-tspl rejects unknown short nicknames.
        repls = [
            ('*NickName: "iDPRT SP410, 1.4.7"', '*NickName: "4BARCODE 4B-3044TH (300 DPI TSPL)"'),
            ('*DefaultPageSize: w100h150', '*DefaultPageSize: w100h60\n*PageSize w100h60/100mm x 60mm: "<</PageSize[283 170]/ImagingBBox null>>setpagedevice"'),
            ('*DefaultPageRegion: w100h150', '*DefaultPageRegion: w100h60\n*PageRegion w100h60/100mm x 60mm: "<</PageSize[283 170]/ImagingBBox null>>setpagedevice"'),
            ('*DefaultImageableArea: w100h150', '*DefaultImageableArea: w100h60\n*ImageableArea w100h60/100mm x 60mm: "0 0 283 170"'),
            ('*DefaultPaperDimension: w100h150', '*DefaultPaperDimension: w100h60\n*PaperDimension w100h60/100mm x 60mm: "283 170"'),
            (
                '*DefaultResolution: 203dpi\n*Resolution 203dpi/203 DPI: "<</HWResolution[203 203]/cupsBitsPerColor 1/cupsRowCount 0/cupsRowFeed 0/cupsRowStep 0/cupsColorSpace 3>>setpagedevice"',
                '*DefaultResolution: 300dpi\n*Resolution 300dpi/300 DPI: "<</HWResolution[300 300]/cupsBitsPerColor 1/cupsRowCount 0/cupsRowFeed 0/cupsRowStep 0/cupsColorSpace 3>>setpagedevice"\n*Resolution 203dpi/203 DPI: "<</HWResolution[203 203]/cupsBitsPerColor 1/cupsRowCount 0/cupsRowFeed 0/cupsRowStep 0/cupsColorSpace 3>>setpagedevice"',
            ),
            (
                '*ColorOption None/None:\t\t\t"<</HWResolution[203 203]/cupsBitsPerColor 8/cupsColorSpace 3>>setpagedevice"',
                '*ColorOption None/None:\t\t\t"<</cupsBitsPerColor 8/cupsColorSpace 3>>setpagedevice"',
            ),
            (
                '*ColorOption GrayScale/GrayScale:\t"<</HWResolution[203 203]/cupsBitsPerColor 1/cupsRowCount 8/cupsRowFeed 0/cupsRowStep 0/cupsColorSpace 3>>setpagedevice"',
                '*ColorOption GrayScale/GrayScale:\t"<</cupsBitsPerColor 1/cupsRowCount 8/cupsRowFeed 0/cupsRowStep 0/cupsColorSpace 3>>setpagedevice"',
            ),
            ('*DefaultPaperType: None', '*DefaultPaperType: 1'),
        ]
        for old, new in repls:
            assert old in text, f"Missing PPD snippet: {old!r}"
            text = text.replace(old, new, 1)
        with open(dst, "w", encoding="latin1") as f:
            f.write(text)
        EOF
      '')
    ];
  };

  # Enable sound.
  # hardware.pulseaudio.enable = true;
  # OR

	hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
	    General = {
	      Enable = "Source,Sink,Media,Socket";
	      Experimental = true;
	    };
    };
  };

  # Security / Polkit
  security.rtkit.enable = true;
  security.polkit.enable = true;
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (
        subject.isInGroup("users")
          && (
            action.id == "org.freedesktop.login1.reboot" ||
            action.id == "org.freedesktop.login1.reboot-multiple-sessions" ||
            action.id == "org.freedesktop.login1.power-off" ||
            action.id == "org.freedesktop.login1.power-off-multiple-sessions"
          )
        )
      {
        return polkit.Result.YES;
      }
    })
  '';

  security.wrappers.newuidmap = {
    source = "${pkgs-stable.shadow}/bin/newuidmap";
    setuid = true;
  };

  security.wrappers.newgidmap = {
    source = "${pkgs-stable.shadow}/bin/newgidmap";
    setuid = true;
  };

  services = {
    timesyncd.enable = false;

    chrony = {
      enable = true;
      servers = [
        "129.6.15.28"
        "129.6.15.29"
        "132.163.96.1"
        "132.163.96.2"
      ];
    };

    logind.settings = {
      Login = {
        # The power key shuts down right away, no menu (also at the greeter).
        # A block inhibitor, e.g. fwupd mid-flash, still stops it.
        HandlePowerKey = "poweroff";
      };
    };

    asusd.enable = true;
    supergfxd.enable = true;

    tlp = {
      enable = true;
      settings = {
        "START_CHARGE_THRESH_BAT0" = 30;
        "STOP_CHARGE_THRESH_BAT0" = 80;
        RUNTIME_PM_ON_AC = "auto";
        RUNTIME_PM_ON_BAT = "auto";
        # Turbo only burns battery (13650HX bursts to 100+ W); keep it on AC
        CPU_BOOST_ON_AC = 1;
        CPU_BOOST_ON_BAT = 0;
      };
    };

    thermald.enable = true;

    pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      jack.enable = true;
      wireplumber.enable = true;

      extraConfig.pipewire."99-audio" = {
        "context.properties" = {
          "default.clock.rate" = 48000;
          "default.clock.quantum" = 1024;
          "default.clock.min-quantum" = 512;
          "default.clock.max-quantum" = 2048;
        };
      };
    };

    udev.enable = true;
    envfs.enable = true;
    dbus.enable = true;

    fstrim = {
      enable = true;
      interval = "weekly";
    };

    rpcbind.enable = false;
    nfs.server.enable = false;

    flatpak.enable = false;

    blueman.enable = true;

    fwupd.enable = true;

    upower.enable = true;
  
    gnome.gnome-keyring.enable = true;

    # Enable touchpad support (enabled default in most desktopManager).
    libinput.enable = true;

    xserver.xkb = {
      layout = "us";
      variant = "";
    };

    # Enable the OpenSSH daemon.
    openssh.enable = true;
    xserver.videoDrivers = [ "nvidia" ];

    gvfs.enable = true;

    # Display manager: greetd + Noctalia Greeter, see greeter.nix.
  };

  # CPU governor is left to TLP: intel_pstate only offers performance/powersave,
  # so cpuFreqGovernor = "schedutil" was silently ignored.
  powerManagement.enable = true;

  nix = {
    settings = {
      download-attempts = 20;
      http-connections = 30;
      stalled-download-timeout = 600;
      connect-timeout = 60;

      auto-optimise-store = true;
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      substituters = [ "https://hyprland.cachix.org" ];
      trusted-public-keys = [ "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc=" ];
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 7d";
    };
  };

  # Virtualization / Containers
  virtualisation = {
    virtualbox.host.enable = true;

    containers.enable = true;
    containers.storage.settings = {
      storage = {
        driver = "overlay";
        runroot = "/run/containers/storage";
        graphroot = "/var/lib/containers/storage";
        rootless_storage_path = "/tmp/containers-$USER";
        options.overlay.mountopt = "nodev,metacopy=on";
      };
    };

    libvirtd.enable = true;
    # oci-containers.backend = "podman";
    # podman = {
    #   enable = true;
    #   dockerCompat = true;
    #   defaultNetwork.settings.dns_enabled = true;
    # };
    oci-containers.backend = "docker";
    docker.enable = true;
  };

  hardware.nvidia-container-toolkit.enable = true;

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.farzin= {
    shell = pkgs-stable.fish;
    isNormalUser = true;
    subUidRanges = [
      { startUid = 100000; count = 65536; }
    ];
    subGidRanges = [
      { startGid = 100000; count = 65536; }
    ];
    extraGroups = [ "wheel" "docker" "libvirt" "lp" ]; # Enable ‘sudo’ for the user.
    initialPassword = "password"; # Change Later
    packages = with pkgs-stable; [
      tree
    ];
  };

  environment.localBinInPath = true;

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    XDG_SESSION_TYPE = "wayland";
    XDG_CURRENT_DESKTOP = "Hyprland";
    XDG_SESSION_DESKTOP = "Hyprland";

    QT_QPA_PLATFORM = "wayland;xcb";
    QT_QPA_PLATFORMTHEME = "qt6ct";

    # Gradle, Maven and IntelliJ all fall back to JAVA_HOME when no toolchain
    # is pinned; without it they pick whatever `java` happens to be on PATH.
    JAVA_HOME = "${pkgs-stable.openjdk25}";
  };

  # Copy the NixOS configuration file and link it from the resulting system
  # (/run/current-system/configuration.nix). This is useful in case you
  # accidentally delete configuration.nix.
  # system.copySystemConfiguration = true;

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  #
  # Most users should NEVER change this value after the initial install, for any reason,
  # even if you've upgraded your system to a new NixOS release.
  #
  # This value does NOT affect the Nixpkgs-stable version your packages and OS are pulled from,
  # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
  # to actually do that.
  #
  # This value being lower than the current NixOS release does NOT mean your system is
  # out of date, out of support, or vulnerable.
  #
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
  # and migrated your data accordingly.
  #
  # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
  system.stateVersion = "24.11"; # Did you read the comment?
}
