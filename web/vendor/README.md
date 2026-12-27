# Web scanner dependency

The unmodified UMD decoder in `zxing.min.js` comes from `@zxing/library@0.23.0` at `package/umd/index.min.js` in the npm tarball. Its Apache 2.0 license is included in `zxing.LICENSE`. This matches mobile_scanner 7.5.1's ZXing JS reader. Serve the decoder from the same origin. When upgrading mobile_scanner, verify the expected JS version and repeat the Chrome camera test.
