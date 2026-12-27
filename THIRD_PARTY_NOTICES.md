# Third-Party Notices & Attributions

Engage Studio uses zero external Swift package dependencies. It bundles the following open-source/first-party filtering assets under `Resources/AdAccelerator/`:

## Ad Accelerator Engine
- **Files**: `Resources/AdAccelerator/*.js`, `Resources/AdAccelerator/version.txt`
- **Author**: Divyansh Kumar
- **Role**: Native `WKWebView`-bridged video-ad skipper/accelerator, cosmetic filtering, and site-compatibility rules.

## HaGeZi DNS Blocklists
- **Files**: `Resources/AdAccelerator/filters/ads.txt`, `Resources/AdAccelerator/filters/popups.txt`, `Resources/AdAccelerator/filters/threats.txt`
- **Source**: https://github.com/hagezi/dns-blocklists
- **License**: See `Resources/AdAccelerator/filters/LICENSE-HaGeZi.txt` and `Resources/AdAccelerator/filters/NOTICE.md`.

## EasyList Cosmetic Selectors
- **Files**: `Resources/AdAccelerator/filters/cosmetic.json`
- **Source**: Derived from EasyList (https://easylist.to) via Ad Accelerator's filter build pipeline.
- **License**: See `Resources/AdAccelerator/filters/NOTICE.md`.
