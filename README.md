<div align="center">

<img src="assets/banner.webp" alt="Phigros++ Installer" width="100%">

**Turns the Phigros on a jailbroken iPhone or iPad into [Phigros++](https://github.com/ggmolly/PhigrosPlusPlus), on the device.**

[![Phigros++ release](https://img.shields.io/github/v/release/ggmolly/PhigrosPlusPlus?label=Phigros%2B%2B&color=8e6ff7)](https://github.com/ggmolly/PhigrosPlusPlus/releases/latest)
[![apt.phigros.tools](https://img.shields.io/website?url=https%3A%2F%2Fapt.phigros.tools&label=apt.phigros.tools)](https://apt.phigros.tools)
[![Discord](https://img.shields.io/discord/1571608099385770104?label=Discord&logo=discord&logoColor=white&color=5865f2)](https://discord.gg/SY377cGuAn)
[![License](https://img.shields.io/github/license/ggmolly/PhigrosPlusPlus-Installer-iOS)](LICENSE)

[Install](https://apt.phigros.tools) · [Phigros++](https://github.com/ggmolly/PhigrosPlusPlus) · [Docs](https://docs.phigros.tools) · [Android](https://github.com/ggmolly/PhigrosPlusPlus-Installer) · [Discord](https://discord.gg/SY377cGuAn)

</div>

<table>
  <tr>
    <td><img src="assets/installer.webp" alt="The installer, with Phigros++ up to date"></td>
    <td><img src="assets/sileo.webp" alt="The installer's page in Sileo"></td>
  </tr>
</table>

## Features

- **Next to the game**: Phigros++ is an app of its own, made from the Phigros on the device. The game and its save stay as they are.
- **Always the latest**: it fetches the newest Phigros++, checks it against the release key, and carries one for when GitHub can't be reached.
- **Stable or Beta**, to stay on finished releases or try what's coming first, and go back.
- **Updates that keep your data**, when the game changes or Phigros++ needs a new app. The rest updates from inside the game.
- **In Sileo and Zebra**, from a signed source.

## Install

You need Phigros on an iPhone or iPad with iOS 15 or later and a rootless jailbreak, such as Dopamine.

Open [apt.phigros.tools](https://apt.phigros.tools) on it, add the source to Sileo or Zebra and install **Phigros++
Installer**. Then open **Phi++ Installer** on the home screen and tap **Install Phigros++**. Removing the package removes
Phigros++ too. A Phigros++ installed from an IPA has to be deleted first, with its data: to keep the save, turn on "Sync
to phigros.tools" in it and write down the 16 words.

Without a jailbreak, [phigros.tools](https://phigros.tools/phigrospp?device=ios) patches a decrypted IPA in your browser.

## Build

The tools come from `shell.nix` (with direnv, or `nix-shell`):

```sh
make                                   # the package, with the latest Phigros++
make install DEVICE=mobile@<address>   # puts it on a device over SSH
make repo                              # the APT repo, signed with KEY
```

They go in `out/`. The same sources and release always give the same package.

## Layout

- `src/patch.m` copies the game, puts Phigros++ in the copy, signs it and installs it.
- `src/release.m` finds the release, and checks its signature with `release.pub`.
- `src/tweak.m` loads Phigros++ in the copy, and brings the save of Phigros over when the player asks.
- `src/screen.m` is the app's screen, drawn with `src/draw.m`.
- `package/` is the Debian package, `repo/` the APT repo and its pages.

## License

Released under the [AGPL-3.0](LICENSE). The Saira font and the libraries in Phigros++ keep their own licenses, in
[`LICENSES/`](LICENSES). Phigros++ is an unofficial fan project, not affiliated with Pigeon Games.
