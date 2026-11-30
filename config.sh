# VictoriOS apt repository settings, read by scripts/ and the workflows.

# The GitHub organization that owns the VictoriOS repos and serves this one on Pages
# (https://$ORG.github.io/victorios-apt).
ORG=${VICTORIOS_ORG:-VictoriousOS}

# Ubuntu release the packages are built for (Ubuntu 26.04)
SUITE=resolute
COMPONENT=main
ARCHES="amd64"

# Releases kept per package (the newest first), so a bad update can be rolled back
KEEP=2

# The repos whose GitHub releases carry .deb files for this repository (in $ORG unless
# given as owner/name)
REPOS="
victorios
victorios-controlpanel
victorios-hub
victorios-taskbar
victorios-installer-prompt
victorios-startmenu
vic-uac
victorios-setup
tcgm/WinnuxFileExplorer
"
