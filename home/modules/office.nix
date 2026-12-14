# home/modules/office.nix
#
# LibreOffice, and the defaults that make Word, Excel and PowerPoint files open
# in it. Microsoft's own web apps were tried as PWAs first: they only open files
# that already live in OneDrive/SharePoint, so they cannot be a default
# application for anything on disk.
{ lib, pkgs, ... }:
let
  writer = "writer.desktop";
  calc = "calc.desktop";
  impress = "impress.desktop";

  # Names as shared-mime-info spells them (`xdg-mime query filetype <file>`).
  # text/csv is left out on purpose: that is an editor's job here.
  writerTypes = [
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document" # docx
    "application/vnd.openxmlformats-officedocument.wordprocessingml.template" # dotx
    "application/vnd.ms-word.document.macroEnabled.12" # docm
    "application/msword" # doc
    "application/rtf"
    "application/vnd.oasis.opendocument.text" # odt
  ];

  calcTypes = [
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" # xlsx
    "application/vnd.openxmlformats-officedocument.spreadsheetml.template" # xltx
    "application/vnd.ms-excel.sheet.macroEnabled.12" # xlsm
    "application/vnd.ms-excel.sheet.binary.macroEnabled.12" # xlsb
    "application/vnd.ms-excel" # xls
    "application/vnd.oasis.opendocument.spreadsheet" # ods
  ];

  impressTypes = [
    "application/vnd.openxmlformats-officedocument.presentationml.presentation" # pptx
    "application/vnd.openxmlformats-officedocument.presentationml.slideshow" # ppsx
    "application/vnd.openxmlformats-officedocument.presentationml.template" # potx
    "application/vnd.ms-powerpoint.presentation.macroEnabled.12" # pptm
    "application/vnd.ms-powerpoint" # ppt, pps
    "application/vnd.oasis.opendocument.presentation" # odp
  ];
in
{
  home.packages = with pkgs; [
    # "fresh" over the default "still": the newer release has the better
    # import filters for Microsoft's formats, which is all it is used for here.
    libreoffice-fresh

    # Spell checking. LibreOffice bundles no dictionaries on NixOS; its wrapper
    # picks them up from share/hunspell in the user profile.
    hunspellDicts.en_US
    hunspellDicts.de_DE
  ];

  xdg.mimeApps.defaultApplications =
    lib.genAttrs writerTypes (_: [ writer ])
    // lib.genAttrs calcTypes (_: [ calc ])
    // lib.genAttrs impressTypes (_: [ impress ]);
}
