# VictoriOS apt repository

The apt repository that brings updates of VictoriOS's own packages (Start menu, taskbar, Control Panel, Hub, User Account Control, ...) to installed systems. It is served on GitHub Pages at **https://victoriousos.github.io/victorios-apt** and signed with the VictoriOS archive key:

```
D0A976D2F0F1B1E2D6D61FFA9ED5F900EB5D4843  VictoriOS Archive Signing Key
```

VictoriOS adds it at install time (`victorios/hooks/10-apt-sources.sh`). On another Ubuntu 26.04 system:

```sh
sudo curl -fsSL https://victoriousos.github.io/victorios-apt/victorios-archive-keyring.gpg \
    -o /usr/share/keyrings/victorios-archive-keyring.gpg
# check: gpg --show-keys /usr/share/keyrings/victorios-archive-keyring.gpg shows the fingerprint above
sudo tee /etc/apt/sources.list.d/victorios.sources <<EOF
Types: deb
URIs: https://victoriousos.github.io/victorios-apt
Suites: resolute
Components: main
Signed-By: /usr/share/keyrings/victorios-archive-keyring.gpg
EOF
sudo apt update
```

## How a release gets here

1. A component repo is tagged `vX.Y.Z` (the version in its packaging). Its `.github/workflows/release.yml` calls [`release-deb.yml`](.github/workflows/release-deb.yml) here, which builds the `.deb` files in Ubuntu 26.04, checks that their version is the tag's, and publishes them as a GitHub release.
2. [`publish.yml`](.github/workflows/publish.yml) runs every 30 minutes (and on a push here, or by hand). It downloads the `.deb` files of the newest releases of every repo in [`config.sh`](config.sh) ([`scripts/collect.sh`](scripts/collect.sh)). If they changed, it builds the repository with `apt-ftparchive`, signs it ([`scripts/build-repo.sh`](scripts/build-repo.sh)) and deploys it to Pages.

The two newest releases of each package are kept, so `apt install package=<older version>` can roll back a bad update.

To release, in a component repo: set the version in its packaging, commit, then `git tag v1.2.3 && git push origin main v1.2.3`.

## The signing key

`scripts/make-key.sh` made the key once. The public key and its fingerprint are in [`keys/`](keys). The secret key is the `APT_SIGNING_KEY` Actions secret of this repo, with an offline backup kept by the maintainers. Losing it means making a new key and shipping it to every installed system in a package update signed by the old one, so keep the backup.

## Test

`tests/repo-test.sh` builds a repository from test packages with a throwaway key, serves it over HTTP and uses it with apt: it installs, upgrades to a second release, keeps the first for rollback, and refuses a modified index and a signature by another key.

```sh
docker run --rm -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/repo-test.sh
```
