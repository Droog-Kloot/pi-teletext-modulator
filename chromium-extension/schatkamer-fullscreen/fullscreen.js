/* Pi Teletext Modulator: automatic Schatkamer PAL fullscreen.
 * All content remains in the existing Chromium window: no video downloads.
 * CSS fullscreen does not require the browser's user-activation permission.
 * Esc exits. Only activate videos with non-zero video dimensions.
 */
(() => {
  "use strict";
  if (window.__ptmSchatkamerFullscreen) return;
  window.__ptmSchatkamerFullscreen = true;

  let current = null;
  let currentVideo = null;
  let style = null;
  const dismissed = new WeakSet();

  const PLAYER_SELECTORS = [
    ".video-js", ".vjs-player", ".jwplayer", ".plyr",
    ".shaka-video-container", ".media-player", ".video-player",
    "[data-testid*='player']", "[class*='videoPlayer']",
    "[class*='VideoPlayer']"
  ].join(", ");

  function pickContainer(video) {
    // Prefer the actual video player, which includes the playback controls.
    // Avoid selecting large layout containers if a player can be found.
    const node = video.closest(PLAYER_SELECTORS);
    return node && node !== document.body && node !== document.documentElement
      ? node : video;
  }

  function ensureStyle() {
    if (style) return;
    style = document.createElement("style");
    style.textContent = `
      html.ptm-schatkamer-fullscreen,
      html.ptm-schatkamer-fullscreen body {
        overflow: hidden !important;
      }
      [data-ptm-schatkamer-fullscreen="true"] {
        position: fixed !important;
        inset: 0 !important;
        top: 0 !important;
        left: 0 !important;
        width: 100vw !important;
        height: 100vh !important;
        max-width: none !important;
        max-height: none !important;
        margin: 0 !important;
        padding: 0 !important;
        border: 0 !important;
        border-radius: 0 !important;
        z-index: 2147483647 !important;
        background: #000 !important;
        transform: none !important;
        aspect-ratio: auto !important;
      }
      [data-ptm-schatkamer-fullscreen="true"] video {
        width: 100% !important;
        height: 100% !important;
        object-fit: contain !important;
        max-width: none !important;
        max-height: none !important;
      }
    `;
    (document.head || document.documentElement).appendChild(style);
  }

  function reset() {
    if (current) current.removeAttribute("data-ptm-schatkamer-fullscreen");
    document.documentElement.classList.remove("ptm-schatkamer-fullscreen");
    current = null;
    currentVideo = null;
  }

  function activate(video) {
    if (dismissed.has(video) || !video.videoWidth || !video.videoHeight ||
        video.paused || video.ended) return;
    const container = pickContainer(video);
    if (!document.documentElement.contains(container)) return;
    if (container === current) return;
    reset();
    ensureStyle();
    current = container;
    currentVideo = video;
    container.setAttribute("data-ptm-schatkamer-fullscreen", "true");
    document.documentElement.classList.add("ptm-schatkamer-fullscreen");
  }

  document.addEventListener("playing", event => {
    if (event.target instanceof HTMLVideoElement) activate(event.target);
  }, true);
  document.addEventListener("loadedmetadata", event => {
    if (event.target instanceof HTMLVideoElement) activate(event.target);
  }, true);
  document.addEventListener("ended", event => {
    if (event.target === currentVideo) reset();
  }, true);
  document.addEventListener("keydown", event => {
    if (event.key === "Escape" && current) {
      dismissed.add(currentVideo);
      reset();
    }
  }, true);

  // Handle players already playing when injected, and SPA page navigation.
  const scan = () => {
    if (current && !document.documentElement.contains(current)) reset();
    if (current) return;
    for (const video of document.querySelectorAll("video")) {
      if (!video.paused && !video.ended && video.videoWidth && video.videoHeight) {
        activate(video);
        break;
      }
    }
  };
  document.addEventListener("DOMContentLoaded", scan, {once:true});
  setInterval(scan, 1500);
})();
