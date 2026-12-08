# Release notes

Shipyard generates the release title, change bullets, build inputs and footer. The same file becomes
the Sparkle description and GitHub release body.

For the next release, write `release-notes/next/kind` containing `major`, `minor` or `patch`, and add
one plain sentence per `release-notes/next/changes/<slug>` file. Slugs contain lowercase letters,
digits and hyphens. A push to main that changes this repo's code or its Declared state publishes, so
it must carry both. The version is the newest tag stepped by this kind; CI passes it to CMake.

Existing `<tag>.md` files are historical notes for already published releases. New releases use the
directory format; the current generator refuses an unpublished `<tag>.md`.
