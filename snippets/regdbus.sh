#!/bin/bash
. options.conf

base_feed="$feeds_dir/base"
echo "Patch will be applied to $base_feed"

[ ! -d "$base_feed" ] && {
  echo "$base_feed does not exist. Before applying this snippet you must clone the feeds (option -f of cooker)"
  exit 1
}

regdb_pkg="$base_feed/package/firmware/wireless-regdb"
regdb_mk="$regdb_pkg/Makefile"

if [ -f "$regdb_pkg/patches/999-regdbus.patch" ]; then
  echo "-> 999-regdbus.patch already present in feeds/base, nothing to do"
else
  patch_file="$PWD/$tmp_dir/regdb.patch"
cat > $patch_file << EOF
diff --git a/package/firmware/wireless-regdb/patches/999-regdbus.patch b/package/firmware/wireless-regdb/patches/999-regdbus.patch
new file mode 100644
index 0000000000..30213bdeda
--- /dev/null
+++ b/package/firmware/wireless-regdb/patches/999-regdbus.patch
@@ -0,0 +1,36 @@
+Tweak for international waters.
+---
+--- a/db.txt
++++ b/db.txt
+@@ -2034,27 +2034,27 @@
+ country US: DFS-FCC
+ 	# S1G Channel 1-3
+ 	(902 - 904 @ 2), (30)
+ 	# S1G Channel 5-35
+ 	(904 - 920 @ 16), (30)
+ 	# S1G Channel 37-51
+ 	(920 - 928 @ 8), (30)
+ 	(2400 - 2472 @ 40), (30)
+ 	# 5.15 ~ 5.25 GHz: 30 dBm for master mode, 23 dBm for clients
+-	(5150 - 5250 @ 80), (23), AUTO-BW
+-	(5250 - 5350 @ 80), (24), DFS, AUTO-BW
++	(5150 - 5250 @ 80), (30), AUTO-BW
++	(5250 - 5350 @ 80), (30), AUTO-BW
+ 	# This range ends at 5725 MHz, but channel 144 extends to 5730 MHz.
+ 	# Since 5725 ~ 5730 MHz belongs to the next range which has looser
+ 	# requirements, we can extend the range by 5 MHz to make the kernel
+ 	# happy and be able to use channel 144.
+-	(5470 - 5730 @ 160), (24), DFS
++	(5470 - 5730 @ 160), (30)
+ 	(5730 - 5850 @ 80), (30), AUTO-BW
+ 	# https://www.federalregister.gov/documents/2021/05/03/2021-08802/use-of-the-5850-5925-ghz-band
+ 	# max. 33 dBm AP @ 20MHz, 36 dBm AP @ 40Mhz+, 6 dB less for clients
+-	(5850 - 5895 @ 40), (27), NO-OUTDOOR, AUTO-BW, NO-IR
++	(5850 - 5895 @ 40), (30), NO-OUTDOOR, AUTO-BW, NO-IR
+ 	# 6g band
+ 	# https://www.federalregister.gov/documents/2020/05/26/2020-11236/unlicensed-use-of-the-6ghz-band
+ 	(5925 - 7125 @ 320), (12), NO-OUTDOOR, NO-IR
+ 	# 60g band
+ 	# reference: section IV-D https://docs.fcc.gov/public/attachments/FCC-16-89A1.pdf
+ 	# channels 1-6 EIRP=40dBm(43dBm peak)
+ 	(57240 - 71000 @ 2160), (40)

EOF

  if ( cd "$base_feed" && git apply "$patch_file" ); then
    echo "Patch applied, now you can use the special country US when you deploy a mesh network on International Waters"
  else
    echo "ERROR: 999-regdbus.patch does not apply. Either feeds/base is dirty or the OpenWrt source changed; re-derive the patch."
    exit 1
  fi
fi

# ---------------------------------------------------------------------
# Local package version outrun: v<upstream regdb version>-r<pkg release>
#
# OpenWrt's release binary repositories are living objects: the project
# buildbot rebuilds the stable branch and swaps updated packages into
# the published releases/*/packages directories, so the remote regdb
# there outdates any static local version eventually. opkg ranks a
# letter-leading version above every digit-leading one (dpkg-derived
# comparison), so the local package version becomes the upstream one
# with a "v" prefix: it beats every current and future upstream regdb
# version, at build time and on devices after "opkg upgrade".
#
# Variable mapping applied to feeds/base's regdb Makefile:
#   PKG_UPSTREAM_VERSION := <version pinned by the OpenWrt base feed>
#   PKG_VERSION          := v$(PKG_UPSTREAM_VERSION)
#   PKG_BUILD_DIR        := $(BUILD_DIR)/$(PKG_NAME)-$(PKG_UPSTREAM_VERSION)
#   PKG_SOURCE           := $(PKG_NAME)-$(PKG_UPSTREAM_VERSION).tar.xz
# (PKG_UPSTREAM_VERSION follows dnsmasq's naming in the same tree.
# PKG_BUILD_DIR must be overridden because OpenWrt derives it from
# PKG_VERSION by default, pointing at the nonexistent
# wireless-regdb-v<version> directory while the tarball unpacks into
# wireless-regdb-<version>.)
# PKG_HASH and the database content stay untouched, so the built
# regulatory.db still matches the independently validated checksum.
# ---------------------------------------------------------------------
if grep -qF 'PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_UPSTREAM_VERSION)' "$regdb_mk"; then
  echo "-> regdb Makefile already carries the local v-outrun version, nothing to do"
elif grep -qF 'PKG_VERSION:=v$(PKG_UPSTREAM_VERSION)' "$regdb_mk"; then
  # v-outrun mapping from an earlier snippet version, without the build dir
  sed -i '/^PKG_VERSION:=v\$(PKG_UPSTREAM_VERSION)/a PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_UPSTREAM_VERSION)' "$regdb_mk"
  echo "-> regdb Makefile updated with the local build directory mapping"
else
  if ! grep -qF 'PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.xz' "$regdb_mk"; then
    echo 'ERROR: the regdb Makefile does not carry PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.xz as expected'
    echo "Either feeds/base is in an unexpected state or the OpenWrt source changed; re-derive the tweak."
    exit 1
  fi
  [ "$(grep -c '^PKG_VERSION:=' "$regdb_mk")" -eq 1 ] || {
    echo "ERROR: expected exactly one PKG_VERSION definition in the regdb Makefile"
    echo "Either feeds/base is in an unexpected state or the OpenWrt source changed; re-derive the tweak."
    exit 1
  }
  sed -i '/^PKG_SOURCE:=/s/\$(PKG_VERSION)/\$(PKG_UPSTREAM_VERSION)/' "$regdb_mk"
  sed -i 's/^PKG_VERSION:=/PKG_UPSTREAM_VERSION:=/' "$regdb_mk"
  sed -i '/^PKG_UPSTREAM_VERSION:=/a PKG_VERSION:=v$(PKG_UPSTREAM_VERSION)' "$regdb_mk"
  sed -i '/^PKG_VERSION:=v\$(PKG_UPSTREAM_VERSION)/a PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_UPSTREAM_VERSION)' "$regdb_mk"
  echo "-> regdb Makefile updated with the local version mapping"
fi

regdb_orig_version="$(sed -n 's/^PKG_UPSTREAM_VERSION:=//p' "$regdb_mk")"
regdb_orig_release="$(sed -n 's/^PKG_RELEASE:=//p' "$regdb_mk")"
if ! grep -qF 'PKG_VERSION:=v$(PKG_UPSTREAM_VERSION)' "$regdb_mk" \
   || ! grep -qF 'PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_UPSTREAM_VERSION)' "$regdb_mk" \
   || [ -z "$regdb_orig_version" ] \
   || [ "$(grep -c '^PKG_VERSION:=' "$regdb_mk")" -ne 1 ] \
   || [ "$(grep -c '^PKG_UPSTREAM_VERSION:=' "$regdb_mk")" -ne 1 ] \
   || [ "$(grep -c '^PKG_BUILD_DIR:=' "$regdb_mk")" -ne 1 ] \
   || grep -q '^PKG_SOURCE:=.*\$(PKG_VERSION)' "$regdb_mk" \
   || ! grep -q '^PKG_SOURCE:=.*\$(PKG_UPSTREAM_VERSION)' "$regdb_mk"; then
  echo "ERROR: the regdb Makefile does not carry the expected local version mapping"
  echo "Either feeds/base is in an unexpected state or the OpenWrt source changed; re-derive the tweak."
  exit 1
fi

echo "-> wireless-regdb package version: v${regdb_orig_version}-r${regdb_orig_release} (content: upstream ${regdb_orig_version} + 500 + 999)"

exit 0
