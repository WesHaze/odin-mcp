# Release checklist

1. Choose a SemVer version. Use a prerelease suffix until the public API and supported transport profiles are stable. Keep the protocol revision separate.
2. Update the changelog and coverage matrix. Verify the pinned schema checkout and run the [local checks](CONTRIBUTING.md).
3. From a clean main branch, check that HEAD matches origin/main. Verify all CI jobs for that exact commit. Review generated files, licensing notices and the source archive.
4. Create an annotated tag named `vMAJOR.MINOR.PATCH` with any prerelease suffix. Push only that tag. Publish a GitHub Release from the verified tag with its changes, compatibility limits and installation instructions. Select the prerelease flag for previews.
5. Check the release URL and resolve the remote tag back to the tested commit. Test the example from a fresh checkout. Never move a published tag. Correct mistakes in a new patch or prerelease.
