{ pkgs, ... }:

# Torrents, downloads, cloud storage and file sync.
{
  home.packages = with pkgs; [
    qbittorrent
    nicotine-plus
    newsflash
    yt-dlp
    localsend
    syncthingtray
    megacmd
    megasync

    wireguard-tools
  ];
}
