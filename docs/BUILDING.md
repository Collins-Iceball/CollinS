# Build the CollinS ISO

You need an x86-64 computer running Ubuntu or Debian, an internet connection and about 21 GB of free
space on an ext4, btrfs or xfs drive. The first build downloads several gigabytes.

```sh
git clone https://github.com/Collins-Iceball/CollinS.git
cd CollinS
sudo bash tools/build-collins.sh
```

The script creates a Debian 13 build environment, compiles CollinS inside it and produces the ISO in
`/var/tmp/collins-builder/iso/`. If the connection drops, run it again: downloaded packages are kept.

To build on another drive:

```sh
sudo BUILD_DIR=/media/you/DRIVE/collins bash tools/build-collins.sh
```
