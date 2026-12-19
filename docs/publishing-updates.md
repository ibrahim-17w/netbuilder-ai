# Publishing updates for NetBuilder

The Windows and Android clients starting with 1.3.6+13 read the same public feed as the website. No database edits or new website deployment are needed for each release.

1. Build and verify each package. Match its version and build number to the release tag. Confirm the publisher signature before uploading.
2. Create a draft release at https://github.com/ibrahim-17w/netbuilder-ai/releases. Use a stable tag such as v1.3.7+14 or v1.3.7. Include the build number when publishing another build of the same version.
3. Attach the Windows installer (.exe, .msi or .msix) or a Windows portable ZIP with Windows, Win64 or Portable in the filename. For Android attach the signed release APKs and label the CPU architectures clearly. Include SHA-256 checksums in the notes. The feed checks uploaded filenames and sizes. It cannot verify signatures.
4. Publish when ready. Drafts, prereleases, debug and unsigned filenames, source archives and empty assets do not trigger alerts. Each platform uses its newest eligible version among the 100 most recent releases.
5. Confirm https://netbuilder.vercel.app/api/updates returns a version and a link for each published platform. Allow about ten minutes for the edge cache. Inspect the download page in English and Arabic, then check Settings → About on an older update-capable client.

The website compares releases against its original 1.2.1 baseline and checks again on tab return or after 30 minutes. The app checks on launch and resume with a 12-hour cache. A manual check bypasses that local cache and dismissal. Offline and local-only modes skip checks. The app sends no project content or installed version. The link opens the GitHub release for user review. Nothing is installed automatically.

To withdraw a faulty release, unpublish it on GitHub. Clients may still show its notice until cached results expire. Publish a higher version for a replacement.

## Checks

Run node --test updates.test.mjs in the website repository and flutter test test/update_service_test.dart test/version_contract_test.dart in the app repository.
