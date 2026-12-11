# Release notes

One file per version: `v<version>.md`, with what got added and what got fixed. The text of each file is also the text of its GitHub release.
The files are copied to `dev` by the release script; `main` only takes pull requests from `dev`. On each push to `main`, and after each new release is published, a workflow copies every note into its release.
