{ pkgs, lib, ... }:

{
  # Декларативное управление Flatpak через модуль nix-flatpak
  services.flatpak = {
    enable = true;

    # Автоматическая установка и обновление пакетов при выполнении nixos-rebuild switch
    update.onActivation = true;

    # Репозиторий Flathub для базовых рантаймов (org.freedesktop.Platform)
    remotes = lib.mkOptionDefault [
      {
        name = "flathub";
        location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
      }
    ];

    # Декларативный список установленных Flatpak-приложений
    packages = [
      # Общий лаунчер экосистемы ArtCraft
      {
        appId = "ai.storyteller.artcraft-launcher";
        sha256 = "sha256-I4glt60/GxY3RCg1fSrMfJfH28XTax1TEj1gSpaZab0=";
        bundle = "${pkgs.fetchurl {
          url = "https://github.com/storytold/craft-launcher/releases/download/v0.19.2/artcraft-launcher-0.19.2-linux-x86_64.flatpak";
          hash = "sha256-I4glt60/GxY3RCg1fSrMfJfH28XTax1TEj1gSpaZab0=";
        }}";
      }

      # PhotoCraft — растровый графический редактор (альтернатива Photoshop)
      {
        appId = "ai.storyteller.photocraft";
        sha256 = "sha256-XJ3rWPB71U8yOl2YW+0pW0xbFXieAmUeLyA9Xo7yEaU=";
        bundle = "${pkgs.fetchurl {
          url = "https://github.com/storytold/photocraft/releases/download/v0.23.1/photocraft-0.23.1-linux-x86_64.flatpak";
          hash = "sha256-XJ3rWPB71U8yOl2YW+0pW0xbFXieAmUeLyA9Xo7yEaU=";
        }}";
      }

      # LightCraft — неразрушающий фоторедактор (альтернатива Lightroom)
      {
        appId = "ai.storyteller.lightcraft";
        sha256 = "sha256-OprriW37e4uh9shudzORL7eu3ymxqZ7uj+lYOZUfdpw=";
        bundle = "${pkgs.fetchurl {
          url = "https://github.com/storytold/lightcraft/releases/download/v0.21.1/lightcraft-0.21.1-linux-x86_64.flatpak";
          hash = "sha256-OprriW37e4uh9shudzORL7eu3ymxqZ7uj+lYOZUfdpw=";
        }}";
      }

      # WordCraft — текстовый процессор (альтернатива MS Word)
      {
        appId = "ai.storyteller.wordcraft";
        sha256 = "sha256-fzkj81N8AgUhMYMHQoIR2AhIzZzLBVJlsj1hOSFmFqk=";
        bundle = "${pkgs.fetchurl {
          url = "https://github.com/storytold/wordcraft/releases/download/v0.18.1/wordcraft-0.18.1-linux-x86_64.flatpak";
          hash = "sha256-fzkj81N8AgUhMYMHQoIR2AhIzZzLBVJlsj1hOSFmFqk=";
        }}";
      }

      # GridCraft — редактор электронных таблиц (альтернатива MS Excel)
      {
        appId = "ai.storyteller.gridcraft";
        sha256 = "sha256-U1KJBHw4keWiOP6qGGCWyjwMKDzf3h4P/3IkD19HXQI=";
        bundle = "${pkgs.fetchurl {
          url = "https://github.com/storytold/gridcraft/releases/download/v0.19.1/gridcraft-0.19.1-linux-x86_64.flatpak";
          hash = "sha256-U1KJBHw4keWiOP6qGGCWyjwMKDzf3h4P/3IkD19HXQI=";
        }}";
      }

      # DeckCraft — редактор презентаций (альтернатива MS PowerPoint)
      {
        appId = "ai.storyteller.deckcraft";
        sha256 = "sha256-CAzYpNL3TKnvVUElR25tKqgOuNxy6rXUEkensX8tbC0=";
        bundle = "${pkgs.fetchurl {
          url = "https://github.com/storytold/deckcraft/releases/download/v0.18.1/deckcraft-0.18.1-linux-x86_64.flatpak";
          hash = "sha256-CAzYpNL3TKnvVUElR25tKqgOuNxy6rXUEkensX8tbC0=";
        }}";
      }

      # FilmCraft — видеоредактор (альтернатива Adobe Premiere)
      {
        appId = "ai.storyteller.filmcraft";
        sha256 = "sha256-ZG7mJ7Obk/5px+y0RyX8lk/UNmDvjPKISz+0jnWawPg=";
        bundle = "${pkgs.fetchurl {
          url = "https://github.com/storytold/filmcraft/releases/download/v0.20.1/filmcraft-0.20.1-linux-x86_64.flatpak";
          hash = "sha256-ZG7mJ7Obk/5px+y0RyX8lk/UNmDvjPKISz+0jnWawPg=";
        }}";
      }
    ];
  };
}
