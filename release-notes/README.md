# Release notes

Shipyard generates the release title, change bullets, build inputs and footer. The same file becomes
the Sparkle description and GitHub release body.

For a new release, create `release-notes/<tag>/kind` containing `major`, `minor` or `patch`, and add
one plain sentence per `release-notes/<tag>/changes/<slug>` file. Slugs contain lowercase letters,
digits and hyphens. These files must be committed before a publishing dispatch. `MAVERICKS_VERSION`
in CMake must agree with the next semver tag derived from the published tags and this kind.

Existing `<tag>.md` files are historical notes for already published releases. New releases use the
directory format; the current generator refuses an unpublished `<tag>.md`.
