# PS (processing system)

The PS side holds the host build scripts, Yocto layer, shared applications, and
per-board profiles that turn a PL XSA into a bootable Linux image.

```text
mpsoc/ps/
  common/      Shared scripts, config templates, Yocto layer, shared apps
  python/      Shared webserver/GUI, module registry, host tests
  <board>/     Board profile, Yocto conf fragment, U-Boot scripts
```

- [`common/README.md`](common/README.md) — shared scripts, config templates,
  shared apps, and the `meta-mpsoc` layer pointer.
- [`common/meta-mpsoc/README.md`](common/meta-mpsoc/README.md) — Yocto layer:
  recipes, bbappends, image config, and how to add a package/overlay.
- [`python/README.md`](python/README.md) — webserver and module registry source
  notes (architecture and data flow are in
  [`doc/webserver.md`](../../doc/webserver.md)).
- [`kr260/README.md`](kr260/README.md) — KR260 profile values, address map,
  boot/network/serial quirks, and board commands.
- [`genesyszuev5/README.md`](genesyszuev5/README.md) — planned board
  placeholder.

Generic build, boot, and testing procedures live in the root docs:
[`doc/getting_started.md`](../../doc/getting_started.md),
[`doc/build.md`](../../doc/build.md), [`doc/boot.md`](../../doc/boot.md),
[`doc/testing.md`](../../doc/testing.md), and
[`doc/architecture.md`](../../doc/architecture.md).
