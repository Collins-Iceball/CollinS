# Install CollinS

CollinS runs on 64-bit x86 PCs only. **Back up your files first.**

Website: [collins-os.netlify.app](https://collins-os.netlify.app/)

1. Get the ISO, `collins-live-<version>-amd64.iso`:
   - **Download it:** [collins-live-0.8.10.1-amd64.iso](https://archive.org/download/collins-live-0.8.10.1-amd64/collins-live-0.8.10.1-amd64.iso)
   - **Checksum (SHA-256):** [collins-live-0.8.10.1-amd64.iso.sha256](https://archive.org/download/collins-live-0.8.10.1-amd64/collins-live-0.8.10.1-amd64.iso.sha256)
   - Or [build it yourself](BUILDING.md).
2. Check the download. Put the ISO and the `.sha256` file in the same folder and run `sha256sum -c collins-live-0.8.10.1-amd64.iso.sha256` on Linux. On Windows, run `Get-FileHash collins-live-0.8.10.1-amd64.iso` in PowerShell and compare the result with the checksum file. If they do not match, download the ISO again.
3. Write it to a USB stick with [Rufus](https://rufus.ie/) or another USB writing tool. This erases the stick.
4. Turn **Secure Boot** off in your computer's firmware settings.
5. Start the computer from the USB stick. You can try CollinS without installing it.
6. Open **Install CollinS**, then choose your language, keyboard, disk and user.
7. Read the summary carefully. Erasing a disk removes everything on it.
8. When it finishes, restart and remove the USB stick.

To try it safely first, use a virtual machine with at least 4 CPUs, 4 GB of memory and a 30 GB disk.
