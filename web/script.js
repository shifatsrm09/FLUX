const releaseEndpoint = "https://api.github.com/repos/shifatsrm09/FLUX/releases/latest";
const portableBadgeLink = document.querySelector("#portable-badge-link");
const networkDownloadLinks = document.querySelectorAll("#network-check-dialog a.network-result-button.positive");
const downloadBadgeLink = document.querySelector("#download-badge-link");
const portableBadgeTotal = document.querySelector("#portable-badge-total");
const downloadCounterUrl = "https://raw.githubusercontent.com/shifatsrm09/FLUX/main/resources/download-button.svg";

async function loadLatestRelease() {
  try {
    const response = await fetch(releaseEndpoint, {
      headers: { Accept: "application/vnd.github+json" },
      cache: "no-store",
    });
    if (!response.ok) throw new Error(`GitHub returned ${response.status}`);

    const release = await response.json();
    const assets = release.assets ?? [];
    const version = release.tag_name?.replace(/^v/i, "");
    const setup = assets.find((asset) => asset.name === `FLUX-${version}-Setup.exe`);
    const portable = assets.find((asset) => /-win64-portable\.zip$/i.test(asset.name));

    if (setup) {
      for (const link of networkDownloadLinks) link.href = setup.browser_download_url;
      if (downloadBadgeLink) downloadBadgeLink.href = setup.browser_download_url;
    }
    if (portable) {
      if (portableBadgeLink) portableBadgeLink.href = portable.browser_download_url;
    }
  } catch {
    // Keep the download links supplied in the HTML when GitHub is unavailable.
  }
}

loadLatestRelease();

async function loadDownloadTotal() {
  const freshCounterUrl = `${downloadCounterUrl}?_=${Date.now()}`;
  try {
    const response = await fetch(freshCounterUrl, { cache: "no-store" });
    if (!response.ok) throw new Error(`GitHub returned ${response.status}`);

    const svg = await response.text();
    const match = svg.match(/TOTAL DOWNLOADS:\s*([\d,]+)/i);
    if (!match) throw new Error("Download count not found");

    const total = Number(match[1].replaceAll(",", "")).toLocaleString();
    portableBadgeTotal.textContent = total;
  } catch {
    portableBadgeTotal.textContent = "—";
  }
}

loadDownloadTotal();
window.setInterval(loadDownloadTotal, 10 * 60 * 1000);

const networkCheckDialog = document.querySelector("#network-check-dialog");
const networkCheckIntro = document.querySelector("#network-check-intro");
const networkCheckPanel = document.querySelector("#network-check-panel");
const networkDialogTitle = document.querySelector("#network-dialog-title");
const networkCheckResults = document.querySelector("#network-check-results");
const networkCheckResult = document.querySelector("#network-check-result");
const networkCheckIndicator = document.querySelector("#network-check-indicator");
const networkSources = [
  { name: "DHAKA FLIX", url: "http://172.16.50.4/", resultId: "#source-result-gateway" },
  { name: "ICC FTP", url: "http://10.16.100.244/login.php", resultId: "#source-result-dashboard" },
  { name: "Circle FTP", url: "http://new.circleftp.net:5000/api/categories", resultId: "#source-result-circle", direct: "#circle-direct" },
];
let activeNetworkChecks = [];
let networkCheckRun = 0;
let localNetworkPermission = "unknown";
getLocalNetworkPermission().then((permission) => {
  localNetworkPermission = permission;
});

document.querySelector("#network-check-open").addEventListener("click", () => {
  networkCheckIntro.hidden = false;
  networkCheckPanel.hidden = true;
  networkCheckResults.hidden = false;
  manualCheckPanel.hidden = true;
  guaranteedCheckButton.setAttribute("aria-expanded", "false");
  networkDialogTitle.textContent = "Before you check";
  if (!networkCheckDialog.open) networkCheckDialog.showModal();
});
document.querySelector("#network-check-proceed").addEventListener("click", () => {
  networkCheckIntro.hidden = true;
  networkCheckPanel.hidden = false;
  showGuaranteedCheck();
});
const guaranteedCheckButton = document.querySelector("#network-guaranteed-check");
const manualCheckPanel = document.querySelector("#network-manual-check");
function showGuaranteedCheck() {
  stopNetworkCheck();
  networkCheckResults.hidden = true;
  manualCheckPanel.hidden = false;
  document.querySelector("#manual-check-copy-status").textContent = "";
  guaranteedCheckButton.setAttribute("aria-expanded", "true");
  networkDialogTitle.textContent = "Guaranteed Check (if single one opens it Works!)";
}
guaranteedCheckButton.addEventListener("click", showGuaranteedCheck);
document.querySelector("#network-auto-check").addEventListener("click", () => {
  manualCheckPanel.hidden = true;
  networkCheckResults.hidden = false;
  guaranteedCheckButton.setAttribute("aria-expanded", "false");
  networkDialogTitle.textContent = "Auto Check";
  runNetworkCheck();
});

document.querySelectorAll(".copy-network-link").forEach((button) => {
  let resetIcon;
  button.addEventListener("click", async () => {
    const url = button.dataset.copyUrl;
    const copyStatus = document.querySelector("#manual-check-copy-status");
    try {
      if (!navigator.clipboard?.writeText) throw new Error("Clipboard unavailable");
      await navigator.clipboard.writeText(url);
    } catch {
      const field = document.createElement("textarea");
      field.value = url;
      field.setAttribute("readonly", "");
      field.style.position = "fixed";
      field.style.opacity = "0";
      document.body.append(field);
      field.select();
      const copied = document.execCommand("copy");
      field.remove();
      if (!copied) {
        copyStatus.textContent = "Couldn’t copy. Select the link and copy it manually.";
        return;
      }
    }

    window.clearTimeout(resetIcon);
    button.classList.add("is-copied");
    copyStatus.textContent = `${button.closest(".manual-check-link").querySelector("strong").textContent} link copied.`;
    resetIcon = window.setTimeout(() => button.classList.remove("is-copied"), 1400);
  });
});
document.querySelector("#network-check-close").addEventListener("click", () => {
  networkCheckDialog.close();
});

networkCheckDialog.addEventListener("close", stopNetworkCheck);
function stopNetworkCheck() {
  networkCheckRun += 1;
  activeNetworkChecks.forEach((controller) => controller.abort());
  activeNetworkChecks = [];
}

async function runNetworkCheck() {
  if (!networkCheckDialog.open) networkCheckDialog.showModal();

  const run = ++networkCheckRun;

  networkCheckResult.textContent = "Checking DHAKA FLIX, ICC FTP, and Circle FTP…";
  networkCheckIndicator.dataset.state = "checking";
  networkSources.forEach((source) => setNetworkSourceResult(source, "checking", "Checking"));

  try {
    const results = await Promise.all(networkSources.map((source) => checkNetworkSource(source, run)));
    if (run !== networkCheckRun) return;

    const reachable = networkSources.filter((_, index) => results[index].reachable);
    if (reachable.length) {
      const names = new Intl.ListFormat("en").format(reachable.map(source => source.name));
      networkCheckResult.textContent = names + (reachable.length === 1 ? " is" : " are") + " reachable. FLUX should work on this network.";
      networkCheckIndicator.dataset.state = "success";
      return;
    }

    const permission = await getLocalNetworkPermission();
    if (run !== networkCheckRun) return;
    localNetworkPermission = permission;
    if (permission === "denied") {
      networkCheckResult.textContent = "Local network access is blocked for this site. Allow it in your browser’s site settings, then try again.";
    } else if (permission === "unsupported") {
      networkCheckResult.textContent = "This browser can’t confirm local network access. Try the latest Chrome or Edge, then allow access if prompted.";
    } else if (permission === "prompt") {
      networkCheckResult.textContent = "Allow local network access for this site in your browser’s site settings, then reload and try again.";
    } else {
      networkCheckResult.textContent = "No automatic check confirmed access. Try the manual links under Guaranteed Check.";
    }
    networkCheckIndicator.dataset.state = "failure";
  } catch (error) {
    if (run === networkCheckRun) {
      const permission = await getLocalNetworkPermission();
      if (run !== networkCheckRun) return;
      localNetworkPermission = permission;
      if (permission === "denied") {
        networkCheckResult.textContent = "Local network access is blocked for this site. Allow it in your browser’s site settings, then try again.";
      } else if (permission === "unsupported") {
        networkCheckResult.textContent = "This browser can’t confirm local network access. Try the latest Chrome or Edge, then allow access if prompted.";
      } else if (permission === "prompt") {
        networkCheckResult.textContent = "Allow local network access for this site in your browser’s site settings, then reload and try again.";
      } else if (activeNetworkChecks.length === 0 || permission === "granted") {
        networkCheckResult.textContent = "No automatic check confirmed access. Try the manual links under Guaranteed Check.";
      } else {
        networkCheckResult.textContent = "The browser blocked this local network check. Try the latest Chrome or Edge and allow access for this site.";
      }
      networkCheckIndicator.dataset.state = "failure";
    }
  } finally {
    if (run === networkCheckRun) {
      activeNetworkChecks = [];
    }
  }
}

async function checkNetworkSource(source, run) {
  const securePage = window.location.protocol === "https:";
  const denied = localNetworkPermission === "denied";
  if (denied && !source.direct) {
    setNetworkSourceResult(source, "failure", "Blocked");
    return { reachable: false, timedOut: false };
  }

  const controller = new AbortController();
  activeNetworkChecks.push(controller);
  const timeout = window.setTimeout(() => controller.abort(), 15000);

  try {
    const options = {
      method: "GET",
      mode: "no-cors",
      cache: "no-store",
      redirect: "follow",
      signal: controller.signal,
      credentials: "omit",
    };
    if (source.direct) {
      // Circle can resolve to a public address. Only mark HTTP as local
      // when trying the secure page's private-network exception.
      if (securePage) {
        const attempts = [fetch(source.url.replace(/^http:/, "https:"), options)];
        if (!denied) attempts.push(fetch(source.url, { ...options, targetAddressSpace: "local" }));
        await Promise.any(attempts);
        controller.abort();
      } else {
        await fetch(source.url, options);
      }
    } else {
      await fetch(source.url, { ...options, targetAddressSpace: "local" });
    }

    if (run === networkCheckRun) setNetworkSourceResult(source, "success", "Reachable");
    return { reachable: true, timedOut: false };
  } catch {
    if (run === networkCheckRun) {
      if (source.direct && securePage) setNetworkSourceResult(source, "unknown", "Unverified");
      else setNetworkSourceResult(source, "failure", controller.signal.aborted ? "Timed out" : "Unavailable");
    }
    return { reachable: false, timedOut: controller.signal.aborted };
  } finally {
    window.clearTimeout(timeout);
  }
}

function setNetworkSourceResult(source, state, label) {
  if (source.direct) document.querySelector(source.direct).hidden = state !== "unknown";
  const result = document.querySelector(source.resultId);
  result.dataset.state = state;
  if (state === "success") {
    result.innerHTML = `<span class="source-result-check" aria-hidden="true">✓</span>${label}`;
  } else if (state === "failure") {
    result.innerHTML = `<span class="source-result-cross" aria-hidden="true">×</span>${label}`;
  } else {
    result.textContent = label;
  }
}

async function getLocalNetworkPermission() {
  if (!navigator.permissions?.query) return "unsupported";
  try {
    const permission = await navigator.permissions.query({ name: "local-network" });
    return permission.state;
  } catch {
    return "unsupported";
  }
}

// Local preview servers may list directories instead of serving index.html.
const privacyLink = document.querySelector(".privacy-link");
const previewHost = /^(?:localhost|.*\.localhost|.*\.local|\[::1\]|[\d.]+)$/i.test(location.hostname);
if (privacyLink && location.protocol === "https:" && !previewHost && !location.port) {
  privacyLink.href = "./privacy_policy";
}
