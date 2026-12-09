// The desktop client's download entry (the web edition is a trial: episodes one to three). ONE setting read by the title
// screen's 「客户端下载」 and the 「下载客户端」 button on episode three's last card (ui/title.js, ui/ceremony.js).
// Empty until an installer exists: both buttons then show their not-yet state (disabled, no link). Put the real page
// here (https only) when the client ships; nothing else needs to change.
export const CLIENT_DOWNLOAD_URL = 'https://github.com/shoal-rat/majo-no-tabitabi/releases/tag/client-v0.1.0-preview';

/** The download page, or null while there is none (an empty or non-https setting counts as none). */
export function clientDownloadUrl() {
  const u = String(CLIENT_DOWNLOAD_URL || '').trim();
  return /^https:\/\/\S+$/.test(u) ? u : null;
}
