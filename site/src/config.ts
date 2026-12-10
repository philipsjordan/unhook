// Everything that changes when the app gets its final name, a domain or a GitHub repo, in one place.
// The values marked "placeholder" don't point anywhere real yet.

const repo = 'https://github.com/USERNAME/unhook'; // placeholder until the repo is public

export const config = {
  /** Provisional, like the app's own APP_NAME in build.sh. */
  appName: 'Unhook',
  /** placeholder: the site's final address */
  siteURL: 'https://unhook.app',
  githubURL: repo,
  /** placeholder: a signed release doesn't exist yet */
  downloadURL: `${repo}/releases/latest`,
  /** placeholder: there's no Homebrew cask yet */
  brew: 'brew install --cask unhook',
  /** Opens a new GitHub issue for a platform request. */
  requestPlatformURL: `${repo}/issues/new?labels=platform&title=Platform%20request%3A%20`,
  changelogURL: `${repo}/releases`,
  /** placeholder: docs live in the README until there's a docs page */
  docsURL: `${repo}#readme`,
  /** placeholder: the X account */
  xURL: 'https://x.com/USERNAME',
  minMacOS: '14',
  authorName: 'Jordan Philips',
  authorURL: 'https://byjordan.xyz',
};
