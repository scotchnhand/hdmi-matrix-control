# Changelog

## [1.7.2](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.7.1...v1.7.2) (2026-12-24)


### Bug Fixes

* **ha:** cap habluetooth below 10 for the integration tests ([#120](https://github.com/scotchnhand/hdmi-matrix-control/issues/120)) ([7f27d0c](https://github.com/scotchnhand/hdmi-matrix-control/commit/7f27d0cea9a418b4983decab1d6ec50569737ccd))

## [1.7.1](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.7.0...v1.7.1) (2026-12-19)


### Bug Fixes

* **ios:** isolate connection sessions and move persistence off the main actor ([#118](https://github.com/scotchnhand/hdmi-matrix-control/issues/118)) ([64a406d](https://github.com/scotchnhand/hdmi-matrix-control/commit/64a406d72697f7f9e1e464b9217fb0c6579ade98))

## [1.7.0](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.6.0...v1.7.0) (2026-12-19)


### Features

* **ios:** add a cache for the last matrix state ([#112](https://github.com/scotchnhand/hdmi-matrix-control/issues/112)) ([3a3697b](https://github.com/scotchnhand/hdmi-matrix-control/commit/3a3697bcbe3448f7af9c5f3ed03be6837cd81554))
* **ios:** show cached state and detect missing network while reconnecting ([#117](https://github.com/scotchnhand/hdmi-matrix-control/issues/117)) ([9b3a2c8](https://github.com/scotchnhand/hdmi-matrix-control/commit/9b3a2c854e49d0ee4b8e1599f8495b2ddf3f068d))
* **themes:** add Diwali theme from a date table ([#115](https://github.com/scotchnhand/hdmi-matrix-control/issues/115)) ([f41c49a](https://github.com/scotchnhand/hdmi-matrix-control/commit/f41c49a9d0cbf209a2564d5197db8f4a74fad53f))
* **themes:** add St. Patrick's, Canada Day and Independence Day themes ([#114](https://github.com/scotchnhand/hdmi-matrix-control/issues/114)) ([9bc80df](https://github.com/scotchnhand/hdmi-matrix-control/commit/9bc80df682cceb2215ef6b7bd609d50d7d6ea47f))
* **themes:** support date-table rules and own-day priority ([#113](https://github.com/scotchnhand/hdmi-matrix-control/issues/113)) ([150b114](https://github.com/scotchnhand/hdmi-matrix-control/commit/150b114cc98b266f3671cad234be4ced49e02536))

## [1.6.0](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.5.1...v1.6.0) (2026-11-21)


### Features

* add opt-in holiday themes to the web and iOS apps ([#105](https://github.com/scotchnhand/hdmi-matrix-control/issues/105)) ([1bbb0e3](https://github.com/scotchnhand/hdmi-matrix-control/commit/1bbb0e3981417b0690a93c4fa62e458c9e02222d))

## [1.5.1](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.5.0...v1.5.1) (2026-11-15)


### Bug Fixes

* **ios:** make connection handling more resilient ([#97](https://github.com/scotchnhand/hdmi-matrix-control/issues/97)) ([3b13415](https://github.com/scotchnhand/hdmi-matrix-control/commit/3b134159188e84b458870f4f40f1d997bb87d2ca))

## [1.5.0](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.4.0...v1.5.0) (2026-10-31)


### Features

* **web-app:** add release updates and dev image support ([#85](https://github.com/scotchnhand/hdmi-matrix-control/issues/85)) ([4ad2533](https://github.com/scotchnhand/hdmi-matrix-control/commit/4ad25331385029c945d0450c656557adcd984bc3))

## [1.4.0](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.3.0...v1.4.0) (2026-10-20)


### Features

* **web-app:** show current version and release updates ([#67](https://github.com/scotchnhand/hdmi-matrix-control/issues/67)) ([41adc7d](https://github.com/scotchnhand/hdmi-matrix-control/commit/41adc7d98b9562803e5f130669d195c4d9960415))

## [1.3.0](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.2.1...v1.3.0) (2026-10-19)


### Features

* **web-app:** liquid-glass styling for the web UI ([#64](https://github.com/scotchnhand/hdmi-matrix-control/issues/64)) ([b55a656](https://github.com/scotchnhand/hdmi-matrix-control/commit/b55a656f291662b9b4116cf83c63b59958d0be87))


### Bug Fixes

* **protocol:** validate network, port index and group before building device commands ([#58](https://github.com/scotchnhand/hdmi-matrix-control/issues/58)) ([cb039f5](https://github.com/scotchnhand/hdmi-matrix-control/commit/cb039f538c10405720900dc5615888bb00c12aac))
* resolve open reliability and accessibility issues ([#66](https://github.com/scotchnhand/hdmi-matrix-control/issues/66)) ([5ebe37e](https://github.com/scotchnhand/hdmi-matrix-control/commit/5ebe37ec62d217be50a50d2409082d373c819126))

## [1.2.1](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.2.0...v1.2.1) (2026-10-18)


### Bug Fixes

* **web-app:** reject cross-origin and non-JSON POSTs to block CSRF ([#54](https://github.com/scotchnhand/hdmi-matrix-control/issues/54)) ([8b7580e](https://github.com/scotchnhand/hdmi-matrix-control/commit/8b7580e5b5bb388be3c8bceaaee32408ff8cb598))

## [1.2.0](https://github.com/scotchnhand/hdmi-matrix-control/compare/v1.1.0...v1.2.0) (2026-10-17)


### Features

* **release:** automate versioning, releases and packaging ([#23](https://github.com/scotchnhand/hdmi-matrix-control/issues/23)) ([b3aabd2](https://github.com/scotchnhand/hdmi-matrix-control/commit/b3aabd212baaa11a266819284adbded87325ac1a))


### Bug Fixes

* **ci:** run HA integration tests on Python 3.14 ([#28](https://github.com/scotchnhand/hdmi-matrix-control/issues/28)) ([3a67052](https://github.com/scotchnhand/hdmi-matrix-control/commit/3a6705221a3ad02705ae1ee96e262ebb954904c7))
* **release:** run release-please against main ([#27](https://github.com/scotchnhand/hdmi-matrix-control/issues/27)) ([0a2282f](https://github.com/scotchnhand/hdmi-matrix-control/commit/0a2282f817388dc491e81238376625535b24039c))
