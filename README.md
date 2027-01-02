# Trakrr

A small Android app for my own Sonarr, Radarr, Jellyfin and Bazarr.

- **Home**: trending movies and shows you do not have yet, one wide banner at
  a time (swipe for the next, ＋ to add it), the next release of
  each title that is not downloaded yet, with its local time, and what Jellyfin
  received last, then what is playing and continue watching (half-watched first, then
  the next episodes)
- Every tab has Activity and Settings at the top; Activity counts stuck
  downloads and server problems
- **Watching** (Jellyfin): what is watched stays Jellyfin's to keep; Trakrr
  shows what to play next and opens it there
- **Activity**: how things stand in a few words, every download with what is wrong with the stuck ones (remove,
  or remove and blocklist), server warnings and free disk space
- **Discover**: trending, popular and recommended
- **Library**: shows and movies, filtered by downloaded or missing,
  sorted by date added, name or size
- **Free up space**: what you have watched, biggest first, to delete together.
  A show still airing loses only its watched episodes and stays in Sonarr
- **Collections**: film series you own part of, and what is missing
- **History** (Jellyfin, from Activity): what you watched, with counts and hours
- **Search**: finds shows and movies together as you type, then add them
- **Title page**: the whole poster, in its own colours, and one large button
  for what to do next: Add to library, Play or Resume, Download, or the
  download's progress. A trailer button sits beside it, then when the next
  episode or release is, or since when a movie has been out. A problem shows
  only when there is one. Below: seasons and episodes (empty, unmonitored
  specials are in the menu), file details, cast, where to watch, similar titles
  and the rest of the collection. Monitoring, releases to pick by hand,
  subtitles, quality and delete are in ⋯ (files are kept unless you tick the
  box). Opened from Trending or a Discover row, a swipe goes to the next title.
- **Settings**: a row for each server saying whether it answers; tap one to
  change it
- **Home screen widget**: coming releases

Posters say in words where a title stands: Missing, 12 of 36 episodes,
Downloading, Stuck, Not released, Not monitored or Waiting to add. On Home and
in your Library, a title that is simply downloaded says nothing. A tick means
watched and nothing else.

Screens open from a saved copy and refresh behind it, so they also work while
the servers are unreachable. Pull down to refresh by hand. Images are
downloaded once.

Trending and Discover leave out what you have watched, even after it is
deleted, as long as Trakrr saw it as watched first.

The app is near black, with fuchsia only on what is chosen, switched on or to be
done next. Artwork brings the rest of the colour: a title page takes its colours
from the poster and the top of Home from the banner.
Pages come into place part by part, unless the phone is set to remove
animations.

## Why isn't it here?

The page of a missing title says why when there is something to do about it:
not monitored, a server problem that stops downloads, or a download that failed.
Otherwise, for something that is out, "Find out why" asks the indexers, and says
whether a release fits (and downloads it) or why each was turned down. The page
searches nothing until you tap.

## Subtitles

With Bazarr, the page of a downloaded title says which subtitles are missing.
"Find missing" lets Bazarr search; "Choose one" asks the providers and lists
what they offer. A show lists the episodes that lack something. A movie that
lacks nothing has "Choose subtitles" in its menu.

## Adding in a hurry

Hold a poster of a title you do not have to add it with your last folder and
quality. The same sheet has "Not interested", which takes it out of Trending and
Discover; Settings can show hidden titles again.

Share a page or link to Trakrr from IMDb, a browser or YouTube. An IMDb or TMDB
link opens that title; anything else is searched for by its name.

## Notifications

Off until turned on in Settings. The phone then checks about every 15 minutes
for downloads that finished or got stuck. It has to reach the servers, so away
from home that means Tailscale. A better copy of something you already have is
not announced.

Something monitored that has been out for a day and is still not here is told of
once, with the reason; finding it can mean one indexer search. Tapping a
notification opens the title, or Activity for a stuck download.

## Disk space

Activity says when a disk will be full if it keeps growing as it did over the
last 30 days, and, with Jellyfin, how much of the library has been watched.

## Adding while away from the servers

With internet but no way to your servers, Search looks on TMDB instead (needs
the TMDB key). Choose folder and quality from the lists saved last time and the
title waits on the phone. It is added once the server answers: at once if the
app is open, otherwise from a background check that Android runs about every
15 minutes, with a notification. Something already added by then is left alone;
a refusal is shown under "Waiting to be added" on Home, with Retry.

A title is only sent to the server it was chosen on. If you change that
server's addresses, or it was queued by 0.3.0, it waits until you tap Send here.

A show can only be queued if TMDB knows its TVDB id. Some phones stop
background work to save battery; then it is sent when the app is next opened.

## Install and update

Get the APK from the [latest release](https://github.com/mahi160/trakrr/releases/latest).
The app then offers new releases itself; Android asks you to allow installs
from Trakrr the first time.

The Android id is still `com.mahi.sifatrr` (the first name), so that older
installs update in place.

Only the arm64 APK is published, as `trakrr-x.y.z.apk`, and the app takes only
that file. Drafts and pre-releases are never offered.

To publish one: bump `version:` in `pubspec.yaml` (both parts of `x.y.z+build`),
commit and push to `main`, then run the `release` workflow in GitHub's Actions
tab with "Publish" on. It runs `./release.sh`, which also works on the owner's
machine and refuses to publish an APK signed with another key. See
[docs/signing.md](docs/signing.md) for the one-time setup and the key's backup.
`./release.sh --check` checks the version without building, `--build` builds and
checks the signature; neither publishes.

If a run fails before "Publishing failed", nothing was published: fix and rerun.
After that message, look at the release page, delete a draft or release left for
that version (and its tag, if it is on the wrong commit), then rerun. The
commit may already be pushed; that is harmless.

## Setup (in the app)

The first launch walks through each service; every step can be skipped, and
Settings changes them later. For each server:

- address, e.g. `192.168.1.10:8989` (add the URL base if you use one)
- optional Tailscale address. When both answer, the encrypted one (Tailscale or
  HTTPS) is used. API keys are only sent to an address that answers like that
  server. A plain home address is still unencrypted: to never send anything that
  way, leave it empty and keep Tailscale on. The plain one is used when the
  encrypted one does not answer, or takes 1.5 seconds longer. A Tailscale
  address is only encrypted while Tailscale is on
- addresses take `http://` or `https://`, a port and a URL base; not a user
  name, password, `?` or `#`
- API key (Sonarr/Radarr: Settings > General > Security; Bazarr: Settings >
  General). Bazarr is optional and set up under Settings, on port 6767

Jellyfin takes no key: sign in with a Quick Connect code, or with a password
that is sent once and not stored.

Movie lists in Discover come from Radarr and need nothing extra. Show lists,
where to watch and similar titles need a free TMDB key from <https://www.themoviedb.org/settings/api>. IMDb
ratings come from Radarr.

The fonts are Figtree and Big Shoulders
(`assets/fonts/OFL.txt`).

## Build

Needs Flutter 3.50.4 (Dart 3.14.4). Building the APK also needs JDK 17 and the
Android SDK with platform 37. Analyzing and testing need neither, and are what
GitHub runs on every push (`.github/workflows/check.yml`).

On the owner's machine Flutter is in `~/development/flutter` (add its `bin` to
`PATH`).

```sh
flutter test
flutter analyze
flutter build apk --release --split-per-abi
```

Most phones need `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.
The release build is signed with this machine's debug key: fine for
sideloading, but an APK built on another machine will not update the install.
