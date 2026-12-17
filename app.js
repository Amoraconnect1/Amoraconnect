
const pages = [...document.querySelectorAll(".page")];
const nav = document.getElementById("mainNav");
const menuToggle = document.getElementById("menuToggle");
const toast = document.getElementById("toast");
let amoraAuthenticated = false;
let amoraVerificationAdmin = false;
let amoraStaffPermissions = [];

function updateAmoraAccess(user) {
  amoraAuthenticated = !!user;
  const memberQuickNav = document.querySelector(".global-feature-nav");
  if (memberQuickNav) memberQuickNav.hidden = !amoraAuthenticated;
  document.querySelectorAll("#mainNav [data-page]").forEach(control => {
    const page = control.dataset.page;
    if (page === "admin-dashboard") { control.hidden = !amoraVerificationAdmin; return; }
    if (page === "staff-dashboard") { control.hidden = !amoraAuthenticated || !amoraStaffPermissions.includes("support"); return; }
    const publicNav = ["home", "login", "signup", "help"].includes(page);
    control.hidden = amoraAuthenticated ? publicNav : !publicNav;
  });
  document.querySelectorAll("[data-page]").forEach(control => {
    if (control.closest("#mainNav") || control.classList.contains("brand") || control.id === "amoraAdminDashboardNav" || control.id === "amoraStaffDashboardNav") return;
    const page = control.dataset.page;
    const publicAction = ["home", "login", "signup", "help"].includes(page);
    control.hidden = !amoraAuthenticated && !publicAction;
  });
}

function showToast(message) {
  if (!toast) return;
  toast.textContent = message;
  toast.classList.add("show");
  window.clearTimeout(showToast.timer);
  showToast.timer = window.setTimeout(() => toast.classList.remove("show"), 4200);
}

let amoraPublicSettings = {
  discover_enabled: true, moments_enabled: true, communities_enabled: true,
  group_dates_enabled: true, events_enabled: true, music_enabled: true,
  premium_memberships_enabled: true, maintenance_mode: false
};

async function loadAmoraPublicSettings() {
  if (!supabase) return;
  try {
    const { data, error } = await supabase.rpc("get_amora_public_settings");
    if (error) throw error;
    if (data && typeof data === "object") amoraPublicSettings = { ...amoraPublicSettings, ...data };
  } catch (error) {
    console.warn("Amora public settings could not be refreshed; using safe defaults.", error);
  }
}

const AMORA_PAGE_FEATURES = {
  discover: "discover_enabled", moments: "moments_enabled",
  communities: "communities_enabled", amoraCommunityDetail: "communities_enabled",
  "group-dates": "group_dates_enabled", events: "events_enabled",
  "music-discovery": "music_enabled", plans: "premium_memberships_enabled"
};

function navigate(pageId) {
  const isOwner = amoraVerificationAdmin;
  if (!isOwner && amoraPublicSettings.maintenance_mode &&
      !["maintenance", "login", "terms", "help"].includes(pageId)) {
    pageId = "maintenance";
  } else if (!isOwner && AMORA_PAGE_FEATURES[pageId] &&
      amoraPublicSettings[AMORA_PAGE_FEATURES[pageId]] === false) {
    pageId = amoraAuthenticated && amoraPublicSettings.discover_enabled !== false ? "discover" : "home";
    showToast("This Amora feature is temporarily unavailable.");
  }
  if (pageId === "staff-dashboard" && !amoraVerificationAdmin && !amoraStaffPermissions.includes("support")) {
    pageId = amoraAuthenticated ? "discover" : "home";
    showToast("Staff support permission is required.");
  }
  if (pageId === "admin-dashboard" && !amoraVerificationAdmin) {
    pageId = amoraAuthenticated ? "discover" : "home";
    showToast("Administrator access is required.");
  }
  if (!amoraAuthenticated && !["home", "login", "signup", "password-recovery", "terms", "help"].includes(pageId)) {
    pageId = "home";
    showToast("Please log in to access Amora features.");
  }
  if (amoraAuthenticated && ["home", "login", "signup"].includes(pageId)) pageId = "discover";
  const target = document.getElementById(pageId);
  if (!target) return;

  // Remember the member's current section so refresh returns to the same place.
  try {
    localStorage.setItem("amoraLastPage", pageId);
  } catch (error) {
    console.warn("Could not save the current Amora page.", error);
  }

  pages.forEach(page => {
    page.classList.toggle("active", page.id === pageId);
  });

  document.querySelectorAll("[data-page]").forEach(control => {
    const isCurrentPage = control.dataset.page === pageId;
    control.classList.toggle(
      "active",
      control.classList.contains("nav-link") && isCurrentPage
    );
    if (control.closest(".global-feature-nav")) {
      control.classList.toggle("selected", isCurrentPage);
      control.setAttribute("aria-current", isCurrentPage ? "page" : "false");
    }
  });

  nav?.classList.remove("open");
  menuToggle?.setAttribute("aria-expanded", "false");
  window.scrollTo({ top: 0, behavior: "smooth" });
  if (pageId === "settings" && amoraAuthenticated && typeof loadAmoraSettingsVisibility === "function") {
    loadAmoraSettingsVisibility().catch(error => console.warn("Could not load profile privacy settings:", error));
  }
  if (pageId === "settings" && amoraAuthenticated && typeof loadAmoraDiscoveryPreferences === "function") {
    loadAmoraDiscoveryPreferences().catch(error => console.warn("Could not load Discover preferences:", error));
  }
  if (pageId === "settings" && amoraAuthenticated && typeof loadAmoraAccountControls === "function") {
    loadAmoraAccountControls().catch(error => console.warn("Could not load account controls:", error));
    loadAmoraMembershipManager().catch(error => console.warn("Could not load membership manager:", error));
  }
  if (pageId === "settings" && amoraAuthenticated && typeof loadAmoraNotificationPreferences === "function") {
    loadAmoraNotificationPreferences().catch(error => console.warn("Could not load notification preferences:", error));
    initializeAmoraPushControls();
  }
  if (pageId === "settings" && amoraAuthenticated && typeof loadAmoraSafetyTools === "function") {
    loadAmoraSafetyTools().catch(error => console.warn("Could not load safety tools:", error));
  }
  if (pageId === "group-dates" && amoraAuthenticated && typeof loadAmoraGroupDates === "function") {
    loadAmoraGroupDates().catch(error => console.warn("Could not load group dates:", error));
  }
  if (pageId === "communities" && amoraAuthenticated && typeof loadAmoraCommunities === "function") {
    loadAmoraCommunities().catch(error => console.warn("Could not load communities:", error));
  }
  if (pageId === "events" && amoraAuthenticated && typeof loadAmoraEvents === "function") {
    loadAmoraEvents().catch(error => console.warn("Could not load events:", error));
  }
  if (pageId === "music-discovery" && amoraAuthenticated && typeof loadAmoraMusicDiscovery === "function") {
    loadAmoraMusicDiscovery().catch(error => console.warn("Could not load music discovery:", error));
  }

}

// HOMEPAGE PHOTO SLIDESHOW — cycles through all five photos every 5 seconds.
(() => {
  const slides = [...document.querySelectorAll(".hc-hero-photo")];
  const dots = [...document.querySelectorAll("[data-hero-slide]")];
  if (slides.length < 2) return;

  let activeSlide = 0;
  let slideTimer;

  const showSlide = index => {
    activeSlide = (index + slides.length) % slides.length;
    slides.forEach((slide, i) => slide.classList.toggle("is-active", i === activeSlide));
    dots.forEach((dot, i) => {
      dot.classList.toggle("active", i === activeSlide);
      dot.setAttribute("aria-current", i === activeSlide ? "true" : "false");
    });
  };

  const restartTimer = () => {
    window.clearInterval(slideTimer);
    slideTimer = window.setInterval(() => showSlide(activeSlide + 1), 5000);
  };

  dots.forEach(dot => dot.addEventListener("click", () => {
    showSlide(Number(dot.dataset.heroSlide));
    restartTimer();
  }));

  document.addEventListener("visibilitychange", () => {
    if (document.hidden) window.clearInterval(slideTimer);
    else restartTimer();
  });

  restartTimer();
})();

const signupForm = document.getElementById("signupForm");
const loginForm = document.getElementById("loginForm");

if (!signupForm || !loginForm) {
  throw new Error("Amora signup or login form was not found.");
}

const signupCard = signupForm.closest(".auth-card");
const loginCard = loginForm.closest(".auth-card");

const signupIntro = signupCard?.querySelector(":scope > .muted");
const loginIntro = loginCard?.querySelector(":scope > .muted");

const signupButton = signupForm.querySelector('button[type="submit"]');
const loginButton = loginForm.querySelector('button[type="submit"]');

const selectedPlanNotice = document.getElementById("selectedPlanNotice");

// AMORA LOCAL CURRENCY DISPLAY
const AMORA_PLAN_PRICES_KES = { free: 0, plus: 299, vip: 499, premium: 799 };
const AMORA_CURRENCY_OPTIONS = [
  ["KES","Kenyan Shilling"],["USD","US Dollar"],["EUR","Euro"],["GBP","British Pound"],
  ["NGN","Nigerian Naira"],["UGX","Ugandan Shilling"],["TZS","Tanzanian Shilling"],
  ["ZAR","South African Rand"],["GHS","Ghanaian Cedi"],["CAD","Canadian Dollar"],
  ["AUD","Australian Dollar"],["INR","Indian Rupee"],["AED","UAE Dirham"],["JPY","Japanese Yen"],["CNY","Chinese Yuan"],["CHF","Swiss Franc"],["SGD","Singapore Dollar"],["SAR","Saudi Riyal"],["BRL","Brazilian Real"],["MXN","Mexican Peso"],["PHP","Philippine Peso"],["IDR","Indonesian Rupiah"],["PKR","Pakistani Rupee"],["PLN","Polish Zloty"],["SEK","Swedish Krona"],["NOK","Norwegian Krone"],["DKK","Danish Krone"],["TRY","Turkish Lira"],["THB","Thai Baht"],["HKD","Hong Kong Dollar"],["NZD","New Zealand Dollar"]
];
let amoraDisplayCurrency = "KES";
let amoraKesRates = { KES: 1 };
const amoraCurrencyNames = Object.fromEntries(AMORA_CURRENCY_OPTIONS);

function formatAmoraPrice(amountKes, currency = amoraDisplayCurrency) {
  const availableRate = Number(amoraKesRates[currency]);
  if (currency !== "KES" && (!Number.isFinite(availableRate) || availableRate <= 0)) {
    return `KSh ${new Intl.NumberFormat("en-KE", { maximumFractionDigits: 0 }).format(amountKes)}`;
  }
  const rate = currency === "KES" ? 1 : availableRate;
  const amount = amountKes * rate;
  try {
    return new Intl.NumberFormat(navigator.language || "en", {
      style: "currency", currency, maximumFractionDigits: 2
    }).format(amount);
  } catch {
    return `${currency} ${amount.toFixed(2)}`;
  }
}

function renderAmoraCurrencyPrices() {
  document.querySelectorAll("[data-price-kes]").forEach(node => {
    const kes = Number(node.dataset.priceKes);
    if (!Number.isFinite(kes)) return;
    node.textContent = formatAmoraPrice(kes);
  });
  const currencyLabel = document.getElementById("amoraCurrencyStatus");
  const hasRate = amoraDisplayCurrency === "KES" || Number.isFinite(Number(amoraKesRates[amoraDisplayCurrency]));
  if (currencyLabel) currencyLabel.textContent = hasRate
    ? `Prices shown in ${amoraCurrencyNames[amoraDisplayCurrency] || amoraDisplayCurrency}. Local conversions are estimates; checkout currently charges in KES.`
    : "Live exchange rate unavailable; showing the base KES price until rates load. Checkout currently charges in KES.";
  updateSelectedPlanNotice();
}

async function initializeAmoraCurrency() {
  const selector = document.getElementById("amoraCurrencySelect");
  const savedCurrency = (() => { try { return localStorage.getItem("amoraDisplayCurrency"); } catch { return null; } })();
  const cached = (() => {
    try { return JSON.parse(localStorage.getItem("amoraCurrencyRates") || "null"); }
    catch { return null; }
  })();
  if (cached?.rates && cached.savedAt && Date.now() - cached.savedAt < 86400000) {
    amoraKesRates = cached.rates;
  }

  // Use an approximate IP country lookup only; no GPS permission or coordinates are requested.
  let detectedCurrency = "";
  try {
    const locationResponse = await fetch("https://ipapi.co/json/", { headers: { Accept: "application/json" } });
    if (locationResponse.ok) {
      const locationData = await locationResponse.json();
      if (typeof locationData?.currency === "string" && /^[A-Z]{3}$/.test(locationData.currency)) {
        detectedCurrency = locationData.currency;
      }
    }
  } catch (error) {
    console.info("Amora currency country lookup unavailable; using browser locale.", error);
  }

  if (!detectedCurrency) {
    const localeRegion = (navigator.language || "").split("-").pop()?.toUpperCase();
    const regionCurrency = {
      KE:"KES", US:"USD", GB:"GBP", UK:"GBP", IE:"EUR", DE:"EUR", FR:"EUR", IT:"EUR",
      ES:"EUR", NL:"EUR", PT:"EUR", BE:"EUR", AT:"EUR", FI:"EUR", GR:"EUR",
      NG:"NGN", UG:"UGX", TZ:"TZS", ZA:"ZAR", GH:"GHS", CA:"CAD", AU:"AUD",
      IN:"INR", AE:"AED"
    };
    detectedCurrency = regionCurrency[localeRegion] || "KES";
  }

  const currencyNames = (() => {
    try { return new Intl.DisplayNames([navigator.language || "en"], { type: "currency" }); }
    catch { return null; }
  })();
  if (savedCurrency && /^[A-Z]{3}$/.test(savedCurrency)) amoraDisplayCurrency = savedCurrency;
  else amoraDisplayCurrency = detectedCurrency;
  if (selector) {
    if (!Array.from(selector.options).some(option => option.value === amoraDisplayCurrency)) {
      const option = document.createElement("option");
      option.value = amoraDisplayCurrency;
      option.textContent = `${amoraDisplayCurrency} — ${currencyNames?.of(amoraDisplayCurrency) || "Local currency"}`;
      selector.append(option);
    }
    selector.value = amoraDisplayCurrency;
    selector.addEventListener("change", () => {
      amoraDisplayCurrency = /^[A-Z]{3}$/.test(selector.value) ? selector.value : "KES";
      try { localStorage.setItem("amoraDisplayCurrency", amoraDisplayCurrency); } catch {}
      renderAmoraCurrencyPrices();
    });
  }

  try {
    const rateResponse = await fetch("https://open.er-api.com/v6/latest/KES");
    if (rateResponse.ok) {
      const rateData = await rateResponse.json();
      if (rateData?.result === "success" && rateData.rates) {
        amoraKesRates = { KES: 1, ...rateData.rates };
        try {
          localStorage.setItem("amoraCurrencyRates", JSON.stringify({
            rates: amoraKesRates, savedAt: Date.now()
          }));
        } catch {}
      }
    }
  } catch (error) {
    console.info("Amora exchange-rate lookup unavailable; using cached or KES rates.", error);
  }
  renderAmoraCurrencyPrices();
}


function updateSelectedPlanNotice() {
  const plan = localStorage.getItem("amoraSelectedPlan") || "free";
  const planName = plan.charAt(0).toUpperCase() + plan.slice(1);
  const price = formatAmoraPrice(AMORA_PLAN_PRICES_KES[plan] ?? 0);
  if (selectedPlanNotice) {
    selectedPlanNotice.textContent =
      `Selected plan: ${planName} — ${price}${plan === "free" ? " forever" : " / month"}`;
  }
}

document.addEventListener("click", async event => {
  const control = event.target.closest("[data-page]");
  if (!control) return;
  const selectedPlan = control.dataset.plan;

  if (["free", "plus", "vip", "premium"].includes(selectedPlan)) {
    event.preventDefault();

    localStorage.setItem("amoraSelectedPlan", selectedPlan);
    updateSelectedPlanNotice();

    if (!authReady) {
      showToast("Please wait while Amora checks your login.");
      return;
    }

    try {
      const {
        data: { session }
      } = await supabase.auth.getSession();

      if (session?.user) {
        if (selectedPlan === "free") {
          navigate("home");
          showToast("Your Free membership is selected.");
        } else {
          showToast("Opening your membership checkout...");
          await beginMembershipCheckout(selectedPlan);
        }
      } else {
        navigate("signup");
      }

    } catch (error) {
      console.error("Membership selection error:", error);
      showToast(error.message || "Unable to continue. Please try again.");
    }

    return;
  }

  event.preventDefault();
  navigate(control.dataset.page);
});



menuToggle?.addEventListener("click", () => {
  const open = nav.classList.toggle("open");
  menuToggle.setAttribute("aria-expanded", String(open));
});

updateSelectedPlanNotice();
initializeAmoraCurrency().catch(error => console.warn("Currency display setup failed:", error));

// Add username field.
const displayNameLabel = signupForm.querySelector("label");

const usernameLabel = document.createElement("label");
usernameLabel.append("Username");

const usernameInput = document.createElement("input");
usernameInput.name = "username";
usernameInput.type = "text";
usernameInput.placeholder = "Choose a username";
usernameInput.autocomplete = "username";
usernameInput.minLength = 3;
usernameInput.pattern = "[A-Za-z0-9_]{3,20}";
usernameInput.title = "Use 3–20 letters, numbers or underscores.";
usernameInput.required = true;

usernameLabel.append(usernameInput);
signupForm.insertBefore(usernameLabel, displayNameLabel);

// Add date of birth and enforce the 18+ minimum.
const dobLabel = document.createElement("label");
dobLabel.append("Date of birth");

const dobInput = document.createElement("input");
dobInput.name = "date_of_birth";
dobInput.type = "date";
dobInput.autocomplete = "bday";
dobInput.required = true;

const today = new Date();

const latestDob = new Date(
  today.getFullYear() - 18,
  today.getMonth(),
  today.getDate()
);

dobInput.max = [
  latestDob.getFullYear(),
  String(latestDob.getMonth() + 1).padStart(2, "0"),
  String(latestDob.getDate()).padStart(2, "0")
].join("-");

dobLabel.append(dobInput);

signupForm.insertBefore(
  dobLabel,
  signupForm.querySelector('label input[name="email"]').closest("label")
);

const displayNameInput = signupForm.querySelector('input[name="name"]');

if (displayNameInput) {
  displayNameInput.name = "display_name";
  displayNameInput.autocomplete = "name";
}

if (signupIntro) {
  signupIntro.textContent =
    "Create your secure Amora account. You must be 18 or older and verify your email address.";
}

if (loginIntro) {
  loginIntro.textContent =
    "Sign in securely with the email address and password you registered with.";
}

if (signupButton) {
  signupButton.textContent = "Create account";
}

function setBusy(button, busy, label) {
  if (!button) return;

  button.disabled = busy;
  button.textContent = busy ? "Please wait…" : label;
}

function isAtLeast18(dateString) {
  if (!dateString) return false;

  const dob = new Date(`${dateString}T00:00:00`);

  if (Number.isNaN(dob.getTime())) return false;

  const now = new Date();

  let age = now.getFullYear() - dob.getFullYear();

  const monthDifference = now.getMonth() - dob.getMonth();

  if (
    monthDifference < 0 ||
    (monthDifference === 0 && now.getDate() < dob.getDate())
  ) {
    age--;
  }

  return age >= 18;
}

let supabase;
let authReady = false;

// MEMBERSHIP PAYMENT CHECKOUT
async function refreshAmoraEntitlements(user) {
  const panel = document.getElementById("discoverEntitlementStatus");
  if (!panel) return null;
  if (!user) {
    panel.hidden = true;
    return null;
  }
  panel.hidden = false;
  panel.textContent = "Checking your membership benefits…";
  try {
    const { data, error } = await supabase.rpc("get_amora_entitlement_status");
    if (error) throw error;
    const label = value => value === null ? "Unlimited" : String(value);
    const plan = (data?.plan || "free").toUpperCase();
    panel.textContent = `${plan} · Likes ${data.daily_likes_used}/${label(data.daily_likes_limit)} · Super Likes ${data.daily_super_likes_used}/${label(data.daily_super_likes_limit)} · Priority Likes ${data.daily_priority_likes_used || 0}/${label(data.daily_priority_likes_limit ?? 0)} · Undo ${data.daily_undo_used}/${label(data.daily_undo_limit)} · Boosts ${data.monthly_boost_used}/${data.monthly_boost_limit} this month`;
    return data;
  } catch (error) {
    console.warn("Membership entitlement status unavailable:", error);
    panel.textContent = "Membership benefit counters will appear after the entitlement database migration is applied.";
    return null;
  }
}

async function beginMembershipCheckout(plan) {
  if (plan === "free") {
    navigate("home");
    showToast("Your Free membership is selected.");
    return;
  }

  const { data, error } = await supabase.functions.invoke(
    "initialize-paystack-payment",
    {
      body: { plan }
    }
  );

  if (error) throw error;

  if (!data?.authorization_url) {
    throw new Error("Could not open payment checkout.");
  }

  const checkoutUrl = new URL(data.authorization_url);

  if (
    checkoutUrl.protocol !== "https:" ||
    !(
      checkoutUrl.hostname === "paystack.com" ||
      checkoutUrl.hostname.endsWith(".paystack.com")
    )
  ) {
    throw new Error("Invalid payment checkout address.");
  }

  window.location.assign(checkoutUrl.toString());
}

// VERIFY MEMBERSHIP PAYMENT
async function verifyMembershipPayment() {
  const params = new URLSearchParams(window.location.search);

  if (params.get("payment") !== "callback") return;

  const reference =
    params.get("reference") || params.get("trxref");

  if (!reference) {
    showToast("Payment reference is missing. Please contact support.");
    return;
  }

  const {
    data: { session }
  } = await supabase.auth.getSession();

  if (!session?.user) {
    showToast(
      "Payment returned. Please log in with the account used to pay so we can verify it."
    );
    return;
  }

  for (let attempt = 0; attempt < 10; attempt++) {
    const { data: skinPayment, error: skinError } = await supabase
      .from("profile_skin_purchases").select("status")
      .eq("reference", reference).maybeSingle();
    if (skinError) throw skinError;
    if (skinPayment?.status === "successful") {
      showToast("Obsidian Diamond purchased! It is now yours.");
      const cleanUrl = new URL(window.location.href);
      ["payment", "reference", "trxref"].forEach(key => cleanUrl.searchParams.delete(key));
      window.history.replaceState({}, "", cleanUrl);
      await loadProfileSkins(session.user);
      return;
    }
    if (skinPayment?.status === "failed") {
      showToast("Skin payment was not successful. Please try again.");
      return;
    }
    const { data, error } = await supabase
      .from("membership_payments")
      .select("plan, status")
      .eq("reference", reference)
      .maybeSingle();

    if (error) throw error;

    if (data?.status === "successful") {
      const planName =
        data.plan.charAt(0).toUpperCase() + data.plan.slice(1);

      showToast(`${planName} membership payment confirmed!`);

      const cleanUrl = new URL(window.location.href);

      cleanUrl.searchParams.delete("payment");
      cleanUrl.searchParams.delete("reference");
      cleanUrl.searchParams.delete("trxref");

      window.history.replaceState({}, "", cleanUrl);
      await refreshAmoraEntitlements(session.user);
      await loadProfileSkins(session.user);
      await loadMyProfile(session.user);

      return;
    }

    if (data?.status === "failed") {
      showToast("Payment was not successful. Please try again.");
      return;
    }

    await new Promise(resolve => setTimeout(resolve, 1500));
  }

  showToast(
    "Payment is still being verified. Please check again shortly."
  );
}
// AMORA PROFILE SKIN DISPLAY
function createMemberAvatar(profile, skinId) {
  const wrapper = document.createElement("div");
  wrapper.className = "avatar-skin-wrap";

  let avatar;

  if (profile.avatar_url) {
    avatar = document.createElement("img");
    avatar.src = profile.avatar_url;
    avatar.alt = "Member profile photo";
    avatar.loading = "lazy";
  } else {
    avatar = document.createElement("div");
    avatar.textContent = (
      profile.display_name ||
      profile.username ||
      "?"
    ).charAt(0).toUpperCase();
    avatar.classList.add("avatar-a");
  }

  avatar.classList.add("avatar");
  wrapper.append(avatar);

  const skinFiles = {
    "classic-crown": "free-skins.svg",
    "modern-edge": "free-skins.svg",
    "star-glow": "free-skins.svg",
    "cherry-blossom": "free-skins.svg",
    "golden-star": "free-skins.svg",
    "ice-crystal": "free-skins.svg",

    "pink-hearts": "plus-skins.svg",
    "rose-dream": "plus-skins.svg",
    "love-glow": "plus-skins.svg",
    "neon-heart": "plus-skins.svg",
    "purple-galaxy": "plus-skins.svg",
    "velvet-bloom": "plus-skins.svg",

    "royal-gold": "vip-skins.svg",
    "dark-queen": "vip-skins.svg",
    "golden-heart": "vip-skins.svg",
    "neon-crown": "vip-skins.svg",
    "fire-glow": "vip-skins.svg",
    "black-luxury": "vip-skins.svg",

    "crystal-aura": "premium-skins.svg",
    "galaxy-dream": "premium-skins.svg",
    "fire-phoenix": "premium-skins.svg",
    "angel-wings": "premium-skins.svg",
    "diamond-royale": "premium-skins.svg",
    "aurora": "premium-skins.svg",
    "liquid-chrome": "luxury-skins.svg",
    "aurora-glass": "luxury-skins.svg",
    "rose-gold": "luxury-skins.svg",
    "neon-pulse": "luxury-skins.svg",
    "celestial": "luxury-skins.svg",
    "obsidian-diamond": "luxury-skins.svg"
  };

  const file = skinFiles[skinId];

  if (file) {
    const frame = document.createElementNS(
      "http://www.w3.org/2000/svg",
      "svg"
    );

    const use = document.createElementNS(
      "http://www.w3.org/2000/svg",
      "use"
    );

    use.setAttribute("href", `./${file}#${skinId}`);
    frame.classList.add("avatar-skin-overlay");
    frame.append(use);
    wrapper.append(frame);
  }

  return wrapper;
}
// VISUAL INTEREST PICKER
const AMORA_INTEREST_OPTIONS = [
  ["music","🎵","Music"],["travel","✈️","Travel"],["football","⚽","Football"],["anime","🎌","Anime"],
  ["cooking","🍳","Cooking"],["fitness","🏋️","Fitness"],["gaming","🎮","Gaming"],["movies","🎬","Movies"],
  ["books","📚","Books"],["photography","📷","Photography"],["fashion","👗","Fashion"],["nature","🌿","Nature"],
  ["art","🎨","Art"],["dance","💃","Dance"],["food","🍜","Food"],["technology","💻","Technology"],
  ["business","💼","Business"],["pets","🐾","Pets"],["hiking","🥾","Hiking"],["beach","🏖️","Beach"],
  ["family","🏡","Family"],["volunteering","🤝","Volunteering"],["coffee","☕","Coffee"],["nightlife","🌙","Nightlife"]
];
function getAmoraInterestEmoji(value){
  const match=AMORA_INTEREST_OPTIONS.find(item=>item[0]===String(value||"").trim().toLowerCase());
  return match?.[1]||"✨";
}
function renderAmoraInterestPicker(){
  const input=document.getElementById("matchInterests");
  const picker=document.getElementById("amoraInterestPicker");
  if(!input||!picker)return;
  const selected=input.value.split(",").map(value=>value.trim()).filter(Boolean);
  picker.replaceChildren();
  AMORA_INTEREST_OPTIONS.forEach(([value,emoji,label])=>{
    const active=selected.some(item=>item.toLowerCase()===value);
    const chip=document.createElement("button");
    chip.type="button";
    chip.className="amora-interest-chip"+(active?" selected":"");
    chip.setAttribute("aria-pressed",String(active));
    chip.textContent=`${emoji} ${label}`;
    chip.addEventListener("click",()=>{
      const current=input.value.split(",").map(item=>item.trim()).filter(Boolean);
      const index=current.findIndex(item=>item.toLowerCase()===value);
      if(index>=0)current.splice(index,1);
      else if(current.length>=12){showToast("Choose up to 12 interests.");return;}
      else current.push(value);
      input.value=current.join(", ");
      renderAmoraInterestPicker();
    });
    picker.append(chip);
  });
}
document.getElementById("matchInterests")?.addEventListener("input",renderAmoraInterestPicker);
renderAmoraInterestPicker();

// DISCOVER MEMBERS

async function loadDiscover(user) {
  const status = document.getElementById("discoverStatus");
  const grid = document.getElementById("profileGrid");

  if (!status || !grid) return;

  grid.replaceChildren();

  if (!user) {
    await refreshAmoraEntitlements(null);
    status.textContent = "Log in to discover Amora members.";
    return;
  }

  status.textContent = "Finding members...";
  await refreshAmoraEntitlements(user);
  refreshAmoraSpeedDateStatus(user).catch(error=>console.warn("Speed Dating could not be restored:",error));

  try {
    const recommendationResult = await supabase.rpc("get_amora_recommendations");
    let profiles = recommendationResult.data;
    let matchingReady = !recommendationResult.error;
    if (recommendationResult.error) {
      console.warn("Personalised matching is not enabled yet; using standard Discover:", recommendationResult.error.message);
      const fallback = await supabase.from("profiles")
        .select("id, username, display_name, bio, avatar_url, country")
        .eq("is_discoverable", true)
        .in("visibility", ["public", "members"])
        .neq("id", user.id)
        .order("created_at", { ascending: false })
        .limit(30);
      if (fallback.error) throw fallback.error;
      profiles = (fallback.data || []).map(profile => ({
        ...profile, is_verified: false, compatibility_score: null,
        shared_interests: [], match_reasons: [], is_daily_pick: false
      }));
    }

    if (!matchingReady && profiles?.length) {
      const visibleProfiles = [];
      for (const candidate of profiles) {
        const { data: blocked, error: blockError } = await supabase.rpc("are_users_blocked", {
          user_one: user.id, user_two: candidate.id
        });
        if (blockError) throw blockError;
        if (!blocked) visibleProfiles.push(candidate);
      }
      profiles = visibleProfiles;
    }

    if (profiles?.length) {
      const { data: boostedIds, error: boostError } = await supabase.rpc("get_amora_boosted_profile_ids");
      if (boostError) console.info("Profile boost ranking is awaiting entitlement setup:", boostError.message);
      else {
        const boosted = new Set((boostedIds || []).map(item => item.user_id));
        profiles.sort((left, right) => Number(boosted.has(right.id)) - Number(boosted.has(left.id)));
      }
    }

    if (!profiles || profiles.length === 0) {
      status.textContent = matchingReady
        ? "Complete your compatibility profile to get personalised daily recommendations."
        : "No other members yet. Invite someone to join Amora!";
      return;
    }

    const memberIds = profiles.map(profile => profile.id);
    const { data: astrologyRows, error: astrologyError } = await supabase.rpc("get_amora_astrology_compatibility", { p_user_ids: memberIds });
    if (astrologyError) console.warn("Astrology Mode details are unavailable:", astrologyError.message);
    const astrologyMap = new Map((astrologyRows || []).map(item => [item.user_id, item]));
    profiles = profiles.map(profile => ({
      ...profile,
      zodiac_sign: astrologyMap.get(profile.id)?.zodiac_sign || null,
      astrology_compatible: astrologyMap.get(profile.id)?.is_compatible === true
    }));
    const [profileExtrasResult, galleryResult] = await Promise.all([
      supabase.from("member_profile_public_details").select("user_id, favorite_music, education, occupation, languages, prompt_one, prompt_one_answer, prompt_two, prompt_two_answer, voice_intro_path").in("user_id", memberIds),
      supabase.from("member_profile_gallery").select("user_id, public_url, caption, position").in("user_id", memberIds).order("position", { ascending: true })
    ]);
    if (profileExtrasResult.error) console.warn("Extended profile details are awaiting database setup:", profileExtrasResult.error.message);
    if (galleryResult.error) console.warn("Profile galleries are awaiting database setup:", galleryResult.error.message);
    const profileExtras = new Map((profileExtrasResult.data || []).map(item => [item.user_id, item]));
    const profileGalleries = new Map();
    (galleryResult.data || []).forEach(photo => {
      if (!profileGalleries.has(photo.user_id)) profileGalleries.set(photo.user_id, []);
      profileGalleries.get(photo.user_id).push(photo);
    });


    const [skinResult, membershipResult] = await Promise.all([
      supabase.rpc("get_amora_visible_profile_skin_selections", { p_user_ids: memberIds }),
      supabase.rpc("get_amora_visible_profile_memberships", { p_user_ids: memberIds })
    ]);

    if (skinResult.error) console.warn(skinResult.error);
    if (membershipResult.error) console.warn("Membership labels are awaiting database setup:", membershipResult.error.message);

    const skinMap = new Map(
      (skinResult.data || []).map(item => [item.user_id, item.skin_id])
    );
    const membershipMap = new Map(
      (membershipResult.data || []).map(item => [item.user_id, String(item.plan || "").toLowerCase()])
    );

    status.textContent = matchingReady
      ? "Your most compatible matches, ranked using the details you chose to share."
      : "Standard Discover is available. Personalised matching will activate after the matching database setup.";

    profiles.forEach((profile, profileIndex) => {
      const card = document.createElement("article");
      card.className = profileIndex === 0 ? "profile-card discover-featured-card" : "profile-card discover-mini-card";
      card.dataset.matchScore = String(profile.compatibility_score ?? 0);
      card.dataset.country = profile.country || "";
      card.dataset.verified = String(profile.is_verified === true);
      card.dataset.gender = profile.gender || "";
      card.dataset.age = profile.age ? String(profile.age) : "";
      card.dataset.dailyPick = profile.is_daily_pick ? "true" : "false";
      card.dataset.discoverIndex = String(profileIndex);
      card.dataset.astrologyCompatible = String(profile.astrology_compatible === true);
      card.dataset.zodiacSign = profile.zodiac_sign || "";

      const skin = skinMap.get(profile.id) || "classic-crown";
      const avatarStack = document.createElement("div");
      avatarStack.className = "discover-avatar-stack";
      const profileAvatar = createMemberAvatar(profile, skin);
      profileAvatar.setAttribute("role", "button");
      profileAvatar.setAttribute("tabindex", "0");
      profileAvatar.setAttribute("aria-label", "View " + (profile.display_name || profile.username) + "'s full profile");
      avatarStack.append(profileAvatar);
      const membershipPlan = membershipMap.get(profile.id);
      if (["plus", "vip", "premium"].includes(membershipPlan)) {
        const membershipLabel = document.createElement("span");
        membershipLabel.className = "membership-badge " + membershipPlan + "-badge";
        membershipLabel.textContent = membershipPlan.toUpperCase();
        membershipLabel.setAttribute("aria-label", membershipPlan.toUpperCase() + " membership");
        avatarStack.append(membershipLabel);
      }
      card.append(avatarStack);

      const name = document.createElement("h3");
      name.textContent = profile.display_name || profile.username;
      name.setAttribute("role", "button");
      name.setAttribute("tabindex", "0");
      name.setAttribute("aria-label", "View full profile");
      card.append(name);

      const online = document.createElement("span");
      online.className = "online-status";
      online.textContent = onlineUserIds.has(profile.id)
        ? "🟢 Online"
        : "⚫ Offline";
      card.append(online);

      if (profile.country) {
        const country = document.createElement("p");
        country.textContent = profile.country;
        card.append(country);
      }

      const bio = document.createElement("p");
      bio.textContent = profile.bio || "No bio added yet.";
      card.append(bio);
      const extra = profileExtras.get(profile.id);
      const gallery = profileGalleries.get(profile.id) || [];
      if (gallery.length) {
        const galleryStrip = document.createElement("div");
        galleryStrip.className = "amora-discover-gallery";
        gallery.forEach(photo => {
          const image = document.createElement("img");
          image.src = photo.public_url; image.alt = photo.caption || "Member photo"; image.loading = "lazy";
          image.title = photo.caption || "Profile photo";
          galleryStrip.append(image);
        });
        card.append(galleryStrip);
      }
      if (extra?.voice_intro_path) {
        const voice = document.createElement("audio");
        voice.className = "amora-profile-voice";
        voice.controls = true; voice.preload = "none";
        voice.src = supabase.storage.from("profile-media").getPublicUrl(extra.voice_intro_path).data.publicUrl;
        voice.setAttribute("aria-label", "Voice introduction");
        card.append(voice);
      }
      if (extra?.prompt_one && extra?.prompt_one_answer) {
        const prompt = document.createElement("p");
        prompt.className = "amora-profile-prompt";
        prompt.textContent = extra.prompt_one + " " + extra.prompt_one_answer;
        card.append(prompt);
      }
      if (extra?.prompt_two && extra?.prompt_two_answer) {
        const prompt = document.createElement("p");
        prompt.className = "amora-profile-prompt";
        prompt.textContent = extra.prompt_two + " " + extra.prompt_two_answer;
        card.append(prompt);
      }
      const details = [extra?.favorite_music && "♫ " + extra.favorite_music, extra?.education && "Education: " + extra.education, extra?.occupation && "Occupation: " + extra.occupation, extra?.languages?.length && "Languages: " + extra.languages.join(", ")].filter(Boolean);
      if (details.length) {
        const detailList = document.createElement("p");
        detailList.className = "amora-profile-details";
        detailList.textContent = details.join(" · ");
        card.append(detailList);
      }


      const tag = document.createElement("span");
      tag.className = "tag";
      tag.textContent = profile.is_verified ? "✓ Verified member" : "Amora member";
      if (profile.is_verified) tag.classList.add("verified-member-tag");
      card.append(tag);
      if (profile.zodiac_sign) {
        const zodiac = document.createElement("span");
        zodiac.className = "amora-zodiac-badge";
        zodiac.textContent = `✧ ${profile.zodiac_sign}`;
        card.append(zodiac);
      }
      if (profile.astrology_compatible) {
        const zodiacMatch = document.createElement("span");
        zodiacMatch.className = "amora-zodiac-match";
        zodiacMatch.textContent = "♈ Zodiac match · For fun";
        card.append(zodiacMatch);
      }
      if (Number.isFinite(profile.compatibility_score)) {
        const compatibility = document.createElement("span");
        compatibility.className = "amora-compatibility-score";
        compatibility.textContent = profile.compatibility_score + "% compatible";
        card.append(compatibility);
      }
      if (profile.is_daily_pick) {
        const daily = document.createElement("span");
        daily.className = "amora-daily-pick";
        daily.textContent = "✦ Daily pick";
        card.append(daily);
      }
      if (profile.shared_interests?.length) {
        const shared = document.createElement("div");
        shared.className = "amora-shared-interest-chips";
        const sharedLabel = document.createElement("small");
        sharedLabel.textContent = "You both like";
        shared.append(sharedLabel);
        profile.shared_interests.slice(0, 4).forEach(value => {
          const chip = document.createElement("span");
          chip.className = "amora-shared-interest-chip";
          chip.textContent = `${getAmoraInterestEmoji(value)} ${value}`;
          shared.append(chip);
        });
        card.append(shared);
      }
      if (profile.match_reasons?.length) {
        const reason = document.createElement("small");
        reason.className = "amora-match-reasons";
        reason.textContent = profile.match_reasons.join(" · ");
        card.append(reason);
      }


      const actions = document.createElement("div");
      actions.style.display = "flex";
      actions.style.gap = "10px";
      actions.style.justifyContent = "center";
      actions.style.flexWrap = "wrap";
      actions.style.marginTop = "18px";

      const passButton = document.createElement("button");
      passButton.type = "button";
      passButton.className = "btn secondary";
      passButton.textContent = "✕ Pass";

      const likeButton = document.createElement("button");
      likeButton.type = "button";
      likeButton.className = "btn primary";
      likeButton.textContent = "♡ Like";

      const priorityButton = document.createElement("button");
      priorityButton.type = "button";
      priorityButton.className = "btn secondary discover-prioritylike";
      priorityButton.textContent = "💎 Priority Like";
      priorityButton.title = "VIP: 3 per day · Premium: 5 per day";

      passButton.addEventListener("click", async () => {
        passButton.disabled = true;
        likeButton.disabled = true;
        priorityButton.disabled = true;

        try {
          const { error } = await supabase
            .from("profile_passes")
            .upsert(
              {
                from_user_id: user.id,
                to_user_id: profile.id
              },
              {
                onConflict: "from_user_id,to_user_id",
                ignoreDuplicates: true
              }
            );

          if (error) throw error;

          card.remove();
          showToast("Profile passed.");

          if (!grid.children.length) {
            status.textContent = "You're all caught up!";
          }
        } catch (error) {
          console.error("Pass error:", error);
          showToast(error.message || "Could not pass this profile.");
          passButton.disabled = false;
          likeButton.disabled = false;
          priorityButton.disabled = false;
        }
      });

      likeButton.addEventListener("click", async () => {
        passButton.disabled = true;
        likeButton.disabled = true;
        priorityButton.disabled = true;

        try {
          const { error } = await supabase.rpc("send_amora_like", {
            p_to_user_id: profile.id
          });
          if (error) throw error;
          await refreshAmoraEntitlements(user);

          const firstUser = user.id < profile.id
            ? user.id
            : profile.id;

          const secondUser = user.id < profile.id
            ? profile.id
            : user.id;

          const { data: match, error: matchError } = await supabase
            .from("matches")
            .select("id")
            .eq("user_a", firstUser)
            .eq("user_b", secondUser)
            .maybeSingle();

          if (matchError) throw matchError;
          card.remove();

          if (match) {
            showToast("It's a match! You can now start chatting.");
            await loadMatchedConversations(user);
          } else {
            showToast("Like sent successfully!");
          }

          if (!grid.children.length) {
            status.textContent = "You're all caught up!";
          }
        } catch (error) {
          console.error("Like error:", error);
          showToast(error.message || "Could not send your like.");
          passButton.disabled = false;
          likeButton.disabled = false;
          priorityButton.disabled = false;
        }
      });

      
      priorityButton.addEventListener("click", async () => {
        passButton.disabled = true;
        likeButton.disabled = true;
        priorityButton.disabled = true;
        try {
          const { error } = await supabase.rpc("send_amora_priority_like", {
            p_to_user_id: profile.id
          });
          if (error) throw error;

          const firstUser = user.id < profile.id ? user.id : profile.id;
          const secondUser = user.id < profile.id ? profile.id : user.id;
          const { data: match, error: matchError } = await supabase
            .from("matches").select("id")
            .eq("user_a", firstUser).eq("user_b", secondUser).maybeSingle();
          if (matchError) throw matchError;

          card.remove();
          await refreshAmoraEntitlements(user);
          if (match) {
            showToast("It's a match! Your Priority Like connected you.");
            await loadMatchedConversations(user);
          } else {
            showToast("Priority Like sent. You'll appear higher in their Likes You list.");
          }
          if (!grid.children.length) status.textContent = "You're all caught up!";
        } catch (error) {
          showToast(error.message || "Priority Like could not be sent.");
          passButton.disabled = false;
          likeButton.disabled = false;
          priorityButton.disabled = false;
        }
      });

const blockButton = document.createElement("button");
blockButton.type = "button";
blockButton.className = "btn secondary";
blockButton.textContent = "🚫 Block";

blockButton.addEventListener("click", async () => {
  if (!confirm("Block this member? They will no longer appear in your Discover feed.")) return;

  blockButton.disabled = true;

  try {
    const { error } = await supabase
      .from("user_blocks")
      .insert({
        blocker_id: user.id,
        blocked_user_id: profile.id
      });

    if (error) throw error;

    card.remove();
    showToast("Member blocked successfully.");

    if (!grid.children.length) {
      status.textContent = "You're all caught up!";
    }
  } catch (error) {
    showToast(error.message || "Could not block this member.");
    blockButton.disabled = false;
  }
});

const reportButton = document.createElement("button");
reportButton.type = "button";
reportButton.className = "btn secondary";
reportButton.textContent = "⚑ Report";

reportButton.addEventListener("click", async () => {
  const reason = prompt(
    "Why are you reporting this member?\n\nEnter one:\nfake_profile\nharassment\ninappropriate_content\nspam\nunderage\nscam\nother"
  );

  const validReasons = [
    "fake_profile",
    "harassment",
    "inappropriate_content",
    "spam",
    "underage",
    "scam",
    "other"
  ];

  if (!reason || !validReasons.includes(reason.trim().toLowerCase())) {
    showToast("Please enter a valid report reason.");
    return;
  }

  const details = prompt("Add any extra details (optional):") || "";

  reportButton.disabled = true;

  try {
    const { error } = await supabase
      .from("member_reports")
      .insert({
        reporter_id: user.id,
        reported_user_id: profile.id,
        reason: reason.trim().toLowerCase(),
        details: details.trim().slice(0, 1000)
      });

    if (error) throw error;

    showToast("Report submitted. Thank you for helping keep Amora safe.");
  } catch (error) {
    showToast(error.message || "Could not submit your report.");
  } finally {
    reportButton.disabled = false;
  }
});

const superLikeButton = document.createElement("button");
superLikeButton.type = "button";
superLikeButton.className = "btn secondary discover-superlike";
superLikeButton.textContent = "⭐ Super Like";
superLikeButton.addEventListener("click", async () => {
  superLikeButton.disabled = true;
  try {
    const { error } = await supabase.rpc("send_amora_super_like", {
      p_to_user_id: profile.id
    });
    if (error) throw error;
    const firstUser = user.id < profile.id ? user.id : profile.id;
    const secondUser = user.id < profile.id ? profile.id : user.id;
    const { data: match, error: matchError } = await supabase
      .from("matches").select("id")
      .eq("user_a", firstUser).eq("user_b", secondUser).maybeSingle();
    if (matchError) throw matchError;
    card.remove();
    if (match) {
      showToast("It's a match! Your Super Like connected you.");
      await loadMatchedConversations(user);
    } else {
      showToast("Super Like sent!");
    }
    await refreshAmoraEntitlements(user);
  } catch (error) {
    showToast(error.message || "Super Like could not be sent.");
    superLikeButton.disabled = false;
  }
});
actions.append(passButton, likeButton, priorityButton, superLikeButton, blockButton, reportButton);

      card.append(actions);

      const openProfileDetails = () => {
        const modal = document.getElementById("amoraDiscoverProfileModal");
        const content = document.getElementById("amoraDiscoverProfileContent");
        if (!modal || !content) return;
        content.replaceChildren();
        [...card.children].filter(child => child !== actions).forEach(child => {
          content.append(child.cloneNode(true));
        });
        modal.hidden = false;
        modal.setAttribute("aria-hidden", "false");
        document.body.classList.add("amora-profile-modal-open");
        document.getElementById("amoraDiscoverProfileClose")?.focus();
      };
      [profileAvatar, name].forEach(trigger => {
        trigger.addEventListener("click", openProfileDetails);
        trigger.addEventListener("keydown", event => {
          if (event.key === "Enter" || event.key === " ") {
            event.preventDefault();
            openProfileDetails();
          }
        });
      });

      let swipeStart = null;
      card.addEventListener("pointerdown", event => {
        if (!event.isPrimary || event.target.closest("button, a, input, select, textarea, audio")) return;
        swipeStart = { x: event.clientX, y: event.clientY, pointerId: event.pointerId };
      });
      card.addEventListener("pointerup", event => {
        if (!swipeStart || event.pointerId !== swipeStart.pointerId ||
            event.target.closest("button, a, input, select, textarea, audio")) {
          swipeStart = null;
          return;
        }
        const dx = event.clientX - swipeStart.x;
        const dy = event.clientY - swipeStart.y;
        swipeStart = null;
        if (Math.abs(dx) < 90 || Math.abs(dx) < Math.abs(dy) * 1.3) return;
        const action = dx > 0 ? likeButton : passButton;
        if (action.disabled) return;
        card.classList.add(dx > 0 ? "swipe-liked" : "swipe-passed");
        action.click();
      });
      card.addEventListener("pointercancel", () => { swipeStart = null; });
      card.addEventListener("lostpointercapture", () => { swipeStart = null; });
      grid.append(card);
    });

    applyAmoraAstrologyMode();
    const travelDestination = localStorage.getItem("amoraTravelDestination");
    const travelInput = document.getElementById("discoverTravelDestination");
    if (travelInput && travelDestination) travelInput.value = travelDestination;
    if (travelDestination) {
      // Accept "Mombasa, Kenya" as a destination and match the country
      // stored on member profiles, rather than searching for the whole phrase.
      const destinationParts = travelDestination.split(",").map(part => part.trim().toLowerCase()).filter(Boolean);
      const destinationCountry = destinationParts.length > 1 ? destinationParts[destinationParts.length - 1] : destinationParts[0];
      let destinationCount = 0;
      [...grid.children].forEach(card => {
        const country = (card.dataset.country || "").toLowerCase();
        const textMatch = card.textContent.toLowerCase().includes(travelDestination.toLowerCase());
        const countryMatch = !!destinationCountry && (country === destinationCountry || country.includes(destinationCountry));
        card.hidden = !(textMatch || countryMatch);
        if (!card.hidden) destinationCount++;
      });
      status.textContent = destinationCount
        ? `Passport Mode: showing ${destinationCount} profile(s) in or matching ${travelDestination}.`
        : `Passport Mode is on for ${travelDestination}, but no matching profiles are in the current recommendations.`;
    }

  } catch (error) {
    console.error("Discover error:", error);
    status.textContent = "Unable to load members. Please refresh.";
    showToast(error.message || "Discover could not load.");
  }
}

// Astrology Mode sorts zodiac-compatible profiles first; it is entertainment, not a prediction.
let amoraAstrologyModeEnabled = false;
function applyAmoraAstrologyMode(){
  const grid=document.getElementById("profileGrid");
  if(!grid)return;
  const cards=[...grid.children];
  cards.sort((a,b)=>{
    if(amoraAstrologyModeEnabled){
      const compatible=Number(b.dataset.astrologyCompatible==="true")-Number(a.dataset.astrologyCompatible==="true");
      if(compatible)return compatible;
    }
    return Number(a.dataset.discoverIndex||0)-Number(b.dataset.discoverIndex||0);
  });
  cards.forEach(card=>grid.append(card));
  return cards.filter(card=>card.dataset.astrologyCompatible==="true").length;
}
document.getElementById("discoverAstrologyMode")?.addEventListener("click",()=>{
  amoraAstrologyModeEnabled=!amoraAstrologyModeEnabled;
  const button=document.getElementById("discoverAstrologyMode");
  const status=document.getElementById("discoverStatus");
  if(button){
    button.textContent=amoraAstrologyModeEnabled?"♈ Astrology Mode: On":"♈ Astrology Mode: Off";
    button.setAttribute("aria-pressed",String(amoraAstrologyModeEnabled));
  }
  const zodiacMatches=applyAmoraAstrologyMode();
  if(amoraAstrologyModeEnabled&&zodiacMatches===0)showToast("No zodiac data is available in these recommendations yet. Add your birth date and complete your dating profile.");
  if(status)status.textContent=amoraAstrologyModeEnabled
    ?"Astrology Mode is on: zodiac-compatible profiles appear first. This is for fun, not a measure of real compatibility."
    :"Astrology Mode is off. Profiles are back in their usual recommendation order.";
});

// Discover profile detail modal controls
const discoverProfileModal = document.getElementById("amoraDiscoverProfileModal");
document.getElementById("amoraDiscoverProfileClose")?.addEventListener("click", () => {
  if (!discoverProfileModal) return;
  discoverProfileModal.hidden = true;
  discoverProfileModal.setAttribute("aria-hidden", "true");
  document.body.classList.remove("amora-profile-modal-open");
});
discoverProfileModal?.addEventListener("click", event => {
  if (event.target !== discoverProfileModal) return;
  discoverProfileModal.hidden = true;
  discoverProfileModal.setAttribute("aria-hidden", "true");
  document.body.classList.remove("amora-profile-modal-open");
});
document.addEventListener("keydown", event => {
  if (event.key !== "Escape" || !discoverProfileModal || discoverProfileModal.hidden) return;
  discoverProfileModal.hidden = true;
  discoverProfileModal.setAttribute("aria-hidden", "true");
  document.body.classList.remove("amora-profile-modal-open");
});

// DISCOVER MEMBER SEARCH
const discoverSearch = document.getElementById("discoverSearch");

discoverSearch?.addEventListener("input", () => {
  const query = discoverSearch.value.trim().toLowerCase();
  const grid = document.getElementById("profileGrid");
  const status = document.getElementById("discoverStatus");

  if (!grid || !status) return;

  let visible = 0;

  [...grid.children].forEach(card => {
    const matches = card.textContent.toLowerCase().includes(query);
    card.hidden = !matches;
    if (matches) visible++;
  });

  if (query) {
    status.textContent = visible
      ? `${visible} member${visible === 1 ? "" : "s"} found.`
      : "No members match your search.";
  } else {
    status.textContent = "Discover members and find your connection.";
  }
});

// DISCOVER FILTERS — supported filters use fields currently present in member cards.
const discoverLocation = document.getElementById("discoverLocation");
const discoverOnlineOnly = document.getElementById("discoverOnlineOnly");
const discoverApplyFilters = document.getElementById("discoverApplyFilters");
const discoverAdvancedToggle = document.getElementById("discoverAdvancedToggle");

const discoverMaxAge = document.getElementById("discoverMaxAge");
discoverMaxAge?.addEventListener("input", () => {
  const output = document.getElementById("discoverMaxAgeValue");
  if (output) output.textContent = Number(discoverMaxAge.value) >= 80 ? "80+" : discoverMaxAge.value;
});
document.getElementById("discoverUndo")?.addEventListener("click", async () => {
  const { data, error } = await supabase.rpc("undo_last_amora_pass");
  if (error) { showToast(error.message || "Undo is not available yet."); return; }
  if (!data) { showToast("There is no recent pass to undo."); return; }
  showToast("Last pass undone.");
  const { data: currentSession } = await supabase.auth.getSession();
  await refreshAmoraEntitlements(currentSession.session?.user || null);
  await supabase.auth.getSession().then(({data}) => loadDiscover(data.session?.user || null));
});
document.getElementById("discoverWhoLiked")?.addEventListener("click", async () => {
  const panel = document.getElementById("discoverLikesPanel");
  if (!panel) return;
  panel.hidden = !panel.hidden;
  if (panel.hidden) return;
  panel.textContent = "Loading people who liked you...";
  try {
    const [{ data: people, error }, { data: authData, error: authError }] = await Promise.all([
      supabase.rpc("get_amora_likes_received_priority"),
      supabase.auth.getUser()
    ]);
    if (error) throw error;
    if (authError) throw authError;
    if (!authData?.user) throw new Error("Please sign in again.");
    if (!people?.length) { panel.textContent = "No likes yet. Your next connection could be around the corner."; return; }
    panel.replaceChildren();
    const title = document.createElement("h3"); title.textContent = "People who liked you"; panel.append(title);
    people.forEach(person => {
      const item = document.createElement("article");
      item.className = "likes-you-item";
      const identity = document.createElement("div");
      identity.className = "likes-you-identity";
      if (person.avatar_url) {
        const avatar = document.createElement("img");
        avatar.src = person.avatar_url; avatar.alt = ""; avatar.loading = "lazy";
        identity.append(avatar);
      }
      const name = document.createElement("strong");
      name.textContent = (person.display_name || person.username || "Amora member") +
        (person.is_super_like ? " · ⭐ Super Like" : "") +
        (person.is_priority ? " · 💎 Priority Like" : "");
      const country = document.createElement("small");
      country.textContent = person.country || "Amora member";
      identity.append(name, country);
      const likeBack = document.createElement("button");
      likeBack.type = "button";
      likeBack.className = "btn primary";
      likeBack.textContent = "♡ Like back";
      likeBack.addEventListener("click", async () => {
        likeBack.disabled = true;
        try {
          const { error: likeError } = await supabase.rpc("send_amora_like", { p_to_user_id: person.id });
          if (likeError) throw likeError;
          const firstUser = authData.user.id < person.id ? authData.user.id : person.id;
          const secondUser = authData.user.id < person.id ? person.id : authData.user.id;
          const { data: match, error: matchError } = await supabase.from("matches").select("id")
            .eq("user_a", firstUser).eq("user_b", secondUser).maybeSingle();
          if (matchError) throw matchError;
          item.remove();
          if (match) {
            showToast("It's a match! You can start chatting.");
            await loadMatchedConversations(authData.user);
          } else {
            showToast("Like sent.");
          }
        } catch (likeError) {
          showToast(likeError.message || "Could not like this member back.");
          likeBack.disabled = false;
        }
      });
      item.append(identity, likeBack);
      panel.append(item);
    });
  } catch (error) { panel.textContent = error.message || "Could not load likes."; }
});

document.getElementById("discoverNearby")?.addEventListener("click", () => {
  const panel = document.getElementById("discoverNearbyPanel");
  if (panel) panel.hidden = !panel.hidden;
});
document.getElementById("discoverFindNearby")?.addEventListener("click", async () => {
  const results = document.getElementById("discoverNearbyResults");
  if (!results) return;
  if (!navigator.geolocation) { results.textContent = "Location services are not supported on this device."; return; }
  results.textContent = "Requesting your location permission...";
  navigator.geolocation.getCurrentPosition(async position => {
    try {
      const { latitude, longitude } = position.coords;
      const share = !!document.getElementById("discoverShareNearby")?.checked;
      const { error: saveError } = await supabase.rpc("save_amora_discovery_location", {
        p_latitude: latitude, p_longitude: longitude, p_share_approximate: share
      });
      if (saveError) throw saveError;
      const { data: people, error } = await supabase.rpc("get_amora_nearby", { p_radius_km: 50 });
      if (error) throw error;
      results.replaceChildren();
      const note = document.createElement("p");
      note.textContent = share
        ? "Approximate distance sharing is on. Your exact location is never shown."
        : "Your location is used privately to find nearby members. You are not sharing your distance.";
      results.append(note);
      if (!people?.length) { const empty = document.createElement("p"); empty.textContent = "No nearby members have chosen to share their approximate distance yet."; results.append(empty); return; }
      people.forEach(person => {
        const item = document.createElement("p");
        item.textContent = (person.display_name || person.username || "Amora member") + " · about " + person.distance_km + " km away";
        results.append(item);
      });
    } catch (error) {
      results.textContent = error.message || "Nearby search could not be completed.";
    }
  }, error => {
    results.textContent = error.code === 1
      ? "Location permission was declined. You can enable it in your phone's site settings."
      : "Could not get your location. Check your phone's location services and try again.";
  }, { enableHighAccuracy: false, timeout: 12000, maximumAge: 300000 });
});
document.getElementById("discoverStopNearby")?.addEventListener("click", async () => {
  const results = document.getElementById("discoverNearbyResults");
  try {
    const { error } = await supabase.rpc("set_amora_nearby_sharing", { p_share: false });
    if (error) throw error;
    const checkbox = document.getElementById("discoverShareNearby");
    if (checkbox) checkbox.checked = false;
    if (results) results.textContent = "You are no longer sharing your approximate distance.";
    showToast("Nearby location sharing stopped.");
  } catch (error) {
    if (results) results.textContent = error.message || "Could not update location sharing.";
  }
});

document.getElementById("discoverTravelMode")?.addEventListener("click", () => {
  const panel = document.getElementById("discoverTravelPanel");
  if (panel) panel.hidden = !panel.hidden;
});
document.getElementById("discoverSaveTravel")?.addEventListener("click", () => {
  const value = document.getElementById("discoverTravelDestination")?.value.trim();
  if (!value) { showToast("Enter a destination first."); return; }
  localStorage.setItem("amoraTravelDestination", value);
  showToast("Travel Mode destination saved on this device.");
  supabase.auth.getSession().then(({data}) => loadDiscover(data.session?.user || null));
});
document.getElementById("discoverClearTravel")?.addEventListener("click", () => {
  localStorage.removeItem("amoraTravelDestination");
  const input = document.getElementById("discoverTravelDestination");
  if (input) input.value = "";
  showToast("Travel Mode turned off.");
  supabase.auth.getSession().then(({data}) => loadDiscover(data.session?.user || null));
});
document.getElementById("discoverBoost")?.addEventListener("click", async event => {
  const button = event.currentTarget;
  if (button) button.disabled = true;
  try {
    const { data: endsAt, error } = await supabase.rpc("activate_amora_profile_boost");
    if (error) throw error;
    const expiry = new Date(endsAt);
    showToast(`Your profile is boosted for 30 minutes, until ${expiry.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" })}.`);
    const { data: currentSession } = await supabase.auth.getSession();
    await refreshAmoraEntitlements(currentSession.session?.user || null);
    await loadDiscover(currentSession.session?.user || null);
  } catch (error) {
    showToast(error.message || "Profile Boost could not be activated.");
  } finally {
    if (button) button.disabled = false;
  }
});

discoverApplyFilters?.addEventListener("click", () => {
  const location = (discoverLocation?.value || "").toLowerCase();
  const onlineOnly = !!discoverOnlineOnly?.checked;
  const verifiedOnly = !!document.getElementById("discoverVerifiedOnly")?.checked;
  const gender = document.getElementById("discoverGender")?.value || "any";
  const maxAge = Number(document.getElementById("discoverMaxAge")?.value || 80);
  const cards = [...(document.getElementById("profileGrid")?.children || [])];
  let shown = 0;
  cards.forEach(card => {
    const text = card.textContent.toLowerCase();
    const locationMatch = !location || text.includes(location);
    const onlineMatch = !onlineOnly || text.includes("online");
    const verifiedMatch = !verifiedOnly || card.dataset.verified === "true";
    const genderMatch = gender === "any" || card.dataset.gender === gender;
    const age = Number(card.dataset.age || 0);
    const ageMatch = maxAge >= 80 ? true : age > 0 && age <= maxAge;
    card.hidden = !(locationMatch && onlineMatch && verifiedMatch && genderMatch && ageMatch);
    if (!card.hidden) shown++;
  });
  const status = document.getElementById("discoverStatus");
  if (status) status.textContent = shown ? `${shown} member${shown === 1 ? "" : "s"} match your filters.` : "No members match these filters.";
});
discoverAdvancedToggle?.addEventListener("click", () => {
  document.getElementById("discoverFilters")?.scrollIntoView({behavior:"smooth",block:"start"});
});
document.getElementById("discoverSeeMore")?.addEventListener("click", () => {
  document.getElementById("profileGrid")?.scrollIntoView({behavior:"smooth",block:"start"});
});


document.querySelectorAll("[data-match-filter]").forEach(button => {
  button.addEventListener("click", () => {
    document.querySelectorAll("[data-match-filter]").forEach(item => {
      const active = item === button;
      item.classList.toggle("active", active);
      item.setAttribute("aria-pressed", String(active));
    });
    const mode = button.dataset.matchFilter;
    const cards = [...(document.getElementById("profileGrid")?.children || [])];
    let visible = 0;
    cards.forEach(card => {
      const score = Number(card.dataset.matchScore || 0);
      const show = mode === "all" || (mode === "daily" && card.dataset.dailyPick === "true") || (mode === "top" && score >= 70);
      card.hidden = !show;
      if (show) visible++;
    });
    const status = document.getElementById("discoverStatus");
    if (status) status.textContent = visible ? (mode === "daily" ? "Your daily recommendations." : mode === "top" ? "Profiles with at least 70% compatibility." : "All recommended matches.") : "No profiles in this group yet. Complete more compatibility answers or check back tomorrow.";
  });
});

// AMORA PROFILE SKIN SELECTION
async function loadProfileSkins(user) {
  if (!supabase) return;
  let currentPlan = "free";
  let selectedSkin = "classic-crown";

  if (user) {
    const { data: subscriptions, error: subscriptionError } = await supabase.from("membership_subscriptions")
      .select("plan, status, current_period_start, current_period_end, created_at")
      .eq("user_id", user.id).eq("status", "active")
      .order("current_period_end", { ascending: false, nullsFirst: true })
      .order("created_at", { ascending: false }).limit(20);
    if (subscriptionError) throw subscriptionError;
    const membershipNow = Date.now();
    const subscription = (subscriptions || []).find(item =>
      (!item.current_period_start || new Date(item.current_period_start).getTime() <= membershipNow) &&
      (!item.current_period_end || new Date(item.current_period_end).getTime() > membershipNow)
    );
    currentPlan = subscription?.plan || "free";

    const { data: selection } = await supabase.from("profile_skin_selections")
      .select("skin_id").eq("user_id", user.id).maybeSingle();
    selectedSkin = selection?.skin_id || selectedSkin;

  }

  const ownMembershipLabel = document.getElementById("profileMembershipBadge");
  if (ownMembershipLabel) {
    ownMembershipLabel.className = "membership-badge " + currentPlan + "-badge";
    ownMembershipLabel.textContent = ["plus", "vip", "premium"].includes(currentPlan) ? currentPlan.toUpperCase() : "";
    ownMembershipLabel.hidden = !["plus", "vip", "premium"].includes(currentPlan);
  }

  document.querySelectorAll(".skin-card[data-skin-id]").forEach(card => {
    const name = card.querySelector("h3")?.textContent.trim();
    const skinId = card.dataset.skinId;
    if (!name || !skinId) return;
    let button = card.querySelector(".skin-select-button");
    if (!button) {
      button = document.createElement("button");
      button.type = "button";
      button.className = "btn secondary full skin-select-button";
      card.append(button);
    }
    const planRank = { free: 0, plus: 1, vip: 2, premium: 3 };
    const skinMinimumPlan = {
      "classic-crown": "free",
      "modern-edge": "free",
      "star-glow": "free",
      "cherry-blossom": "free",
      "golden-star": "free",
      "ice-crystal": "free",
      "pink-hearts": "plus",
      "rose-dream": "plus",
      "love-glow": "plus",
      "neon-heart": "plus",
      "purple-galaxy": "plus",
      "velvet-bloom": "plus",
      "liquid-chrome": "plus",
      "aurora-glass": "plus",
      "royal-gold": "vip",
      "dark-queen": "vip",
      "golden-heart": "vip",
      "neon-crown": "vip",
      "fire-glow": "vip",
      "black-luxury": "vip",
      "rose-gold": "vip",
      "neon-pulse": "vip",
      "crystal-aura": "premium",
      "galaxy-dream": "premium",
      "fire-phoenix": "premium",
      "angel-wings": "premium",
      "diamond-royale": "premium",
      "aurora": "premium",
      "celestial": "premium",
      "obsidian-diamond": "premium"
    };
    const minimumPlan = skinMinimumPlan[skinId] || "premium";
    // The development database still has the legacy paid-skin guard. Keep
    // Obsidian visible as Premium-included but disabled until the tier-based
    // entitlement migration is validated and applied to the backend.
    const tierSkinBackendReady = skinId !== "obsidian-diamond";
    const allowed = tierSkinBackendReady && (planRank[currentPlan] || 0) >= planRank[minimumPlan];
    button.disabled = !tierSkinBackendReady;
    button.textContent = !tierSkinBackendReady ? "Premium update pending" :
      !user ? "Log in to continue" :
      selectedSkin === skinId && allowed ? "Applied" :
      allowed ? "Use this skin" : `Included with ${minimumPlan.charAt(0).toUpperCase() + minimumPlan.slice(1)}`;

    button.onclick = async () => {
      if (!user) {
        showToast("Please log in to continue.");
        navigate("login");
        return;
      }
      if (!allowed) {
        showToast(`This skin is included with ${minimumPlan.charAt(0).toUpperCase() + minimumPlan.slice(1)} membership or above.`);
        navigate("plans");
        return;
      }
      try {
        const { error } = await supabase.rpc("select_amora_profile_skin", {
          p_skin_id: skinId
        });
        if (error) throw error;
        selectedSkin = skinId;
        await loadProfileSkins(user);
        showToast(name + " applied!");
      } catch (error) {
        showToast(error.message || "Could not select this skin.");
      }
    };
  });
}
// IDENTITY VERIFICATION — selfie submission and member status
async function loadIdentityVerification(user) {
  const status = document.getElementById("verificationStatus");
  const form = document.getElementById("verificationForm");
  if (!status || !form) return;
  form.hidden = !user;
  if (!user) {
    status.textContent = "Log in to request identity verification.";
    return;
  }
  status.textContent = "Checking your verification status…";
  try {
    const { data, error } = await supabase
      .from("verification_requests")
      .select("status, submitted_at, review_note")
      .eq("user_id", user.id)
      .maybeSingle();
    if (error) throw error;
    const verified = data?.status === "approved";
    status.className = "verification-status " + (verified ? "is-approved" : data?.status === "pending" ? "is-pending" : data?.status === "rejected" ? "is-rejected" : "");
    if (verified) {
      status.textContent = "✓ Identity verified. Your verified badge is active.";
      form.hidden = true;
    } else if (data?.status === "pending") {
      status.textContent = "⏳ Your selfie is awaiting a manual review. You will see your status here.";
      form.hidden = true;
    } else if (data?.status === "rejected") {
      status.textContent = "Your previous request was not approved." + (data.review_note ? " Review note: " + data.review_note : "") + " You may submit a new selfie.";
      form.hidden = false;
    } else {
      status.textContent = "Not verified yet. Submit a selfie to request a manual review.";
      form.hidden = false;
    }
  } catch (error) {
    console.error("Identity verification status:", error);
    status.textContent = "Verification status is not available yet. The secure database setup must be applied first.";
    form.hidden = true;
  }
}

document.getElementById("verificationForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) {
    showToast("Please wait while Amora connects.");
    return;
  }
  const fileInput = document.getElementById("verificationSelfie");
  const consent = document.getElementById("verificationConsent");
  const button = document.getElementById("verificationSubmit");
  const file = fileInput?.files?.[0];
  if (!file || !consent?.checked) {
    showToast("Choose your selfie and confirm the consent statement.");
    return;
  }
  if (!["image/jpeg", "image/png", "image/webp"].includes(file.type) || file.size > 5 * 1024 * 1024) {
    showToast("Use a JPG, PNG or WEBP selfie smaller than 5 MB.");
    return;
  }
  button.disabled = true;
  button.textContent = "Submitting…";
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in again.");
    const { data: existing, error: existingError } = await supabase
      .from("verification_requests").select("status").eq("user_id", user.id).maybeSingle();
    if (existingError) throw existingError;
    if (existing?.status === "pending" || existing?.status === "approved") {
      throw new Error("You already have a pending or approved verification request.");
    }
    const extension = file.type === "image/jpeg" ? "jpg" : file.type.split("/")[1];
    const path = user.id + "/" + crypto.randomUUID() + "." + extension;
    const { error: uploadError } = await supabase.storage.from("verification-selfies")
      .upload(path, file, { contentType: file.type, upsert: false });
    if (uploadError) throw uploadError;
    if (existing?.status === "rejected") {
      const { error: deleteError } = await supabase.from("verification_requests").delete().eq("user_id", user.id);
      if (deleteError) throw deleteError;
    }
    const { error: requestError } = await supabase.from("verification_requests").insert({
      user_id: user.id, selfie_path: path, status: "pending"
    });
    if (requestError) {
      await supabase.storage.from("verification-selfies").remove([path]);
      throw requestError;
    }
    fileInput.value = "";
    consent.checked = false;
    await loadIdentityVerification(user);
    showToast("Your verification request has been submitted for manual review.");
  } catch (error) {
    console.error("Verification submission:", error);
    showToast(error.message || "Could not submit your verification request.");
  } finally {
    button.disabled = false;
    button.textContent = "Submit for verification";
  }
});

// PHONE VERIFICATION — Supabase Auth sends and verifies the SMS OTP.
function setPhoneVerificationStatus(message, kind = "") {
  const status = document.getElementById("phoneVerificationStatus");
  if (!status) return;
  status.className = "verification-status" + (kind ? " is-" + kind : "");
  status.textContent = message;
}
async function loadPhoneVerification() {
  const form = document.getElementById("phoneVerificationForm");
  if (!form || !supabase) return;
  try {
    const { data: { user }, error } = await supabase.auth.getUser();
    if (error) throw error;
    const number = document.getElementById("verificationPhoneNumber");
    const codeEntry = document.getElementById("phoneCodeEntry");
    if (!user) { setPhoneVerificationStatus("Log in to verify your phone number."); form.hidden = true; return; }
    form.hidden = false;
    if (user.phone) number.value = user.phone;
    if (user.phone_confirmed_at) {
      setPhoneVerificationStatus("✓ Phone number verified.", "approved");
      codeEntry.hidden = true;
    } else {
      setPhoneVerificationStatus(user.phone ? "A phone number is on your account but is not verified yet." : "No verified phone number is linked to your account.");
    }
  } catch (error) {
    setPhoneVerificationStatus(error.message || "Could not check phone verification.");
  }
}
document.getElementById("sendPhoneVerificationCode")?.addEventListener("click", async () => {
  if (!supabase || !authReady) { showToast("Please wait while Amora connects."); return; }
  const phone = document.getElementById("verificationPhoneNumber")?.value.trim();
  if (!/^\+[1-9]\d{7,14}$/.test(phone || "")) { showToast("Enter a valid international number, including + and country code."); return; }
  const button = document.getElementById("sendPhoneVerificationCode");
  button.disabled = true;
  try {
    const { error } = await supabase.auth.updateUser({ phone });
    if (error) throw error;
    document.getElementById("phoneCodeEntry").hidden = false;
    setPhoneVerificationStatus("A verification code was requested. Check your SMS messages and enter the 6-digit code below.", "pending");
    showToast("SMS code requested.");
  } catch (error) {
    setPhoneVerificationStatus(error.message || "Could not send the SMS code.");
    showToast(error.message || "Could not send the SMS code. SMS provider setup may be required.");
  } finally { button.disabled = false; }
});
document.getElementById("phoneVerificationForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const phone = document.getElementById("verificationPhoneNumber")?.value.trim();
  const token = document.getElementById("verificationPhoneCode")?.value.trim();
  if (!/^\+[1-9]\d{7,14}$/.test(phone || "") || !/^\d{6}$/.test(token || "")) { showToast("Enter your international phone number and the 6-digit SMS code."); return; }
  const button = event.currentTarget.querySelector('button[type="submit"]');
  button.disabled = true;
  try {
    const { error } = await supabase.auth.verifyOtp({ phone, token, type: "phone_change" });
    if (error) throw error;
    document.getElementById("verificationPhoneCode").value = "";
    await loadPhoneVerification();
    showToast("Your phone number is verified.");
  } catch (error) {
    setPhoneVerificationStatus(error.message || "The code could not be verified.");
    showToast(error.message || "The SMS code was not accepted.");
  } finally { button.disabled = false; }
});

// ADMIN RISK REVIEW — risk signals are review prompts, never automatic bans.
async function loadAdminRiskQueue(user) {
  const status = document.getElementById("adminRiskStatus");
  const queue = document.getElementById("adminRiskQueue");
  if (!status || !queue) return;
  if (!user || !amoraVerificationAdmin) { status.textContent = "Administrator access required."; queue.replaceChildren(); return; }
  try {
    const { data, error } = await supabase.rpc("admin_list_risk_flags");
    if (error) throw error;
    queue.replaceChildren();
    status.textContent = data?.length ? data.length + " account signal(s) need review." : "No suspicious-account signals are waiting for review.";
    for (const item of (data || [])) {
      const card = document.createElement("article"); card.className = "admin-verification-card";
      const title = document.createElement("h3"); title.textContent = item.display_name || item.username || "Amora member";
      const signal = document.createElement("p"); signal.textContent = item.signal_label + " · " + item.severity + " priority";
      const count = document.createElement("p"); count.textContent = "Related reports: " + item.report_count;
      const when = document.createElement("small"); when.textContent = "Flagged " + new Date(item.created_at).toLocaleString();
      const note = document.createElement("p"); note.textContent = item.signal_summary;
      const actions = document.createElement("div"); actions.className = "admin-verification-actions";
      for (const [decision,label] of [["reviewed","Mark reviewed"],["action_required","Escalate"]]) {
        const button = document.createElement("button"); button.type = "button"; button.className = "btn " + (decision === "action_required" ? "primary" : "secondary"); button.textContent = label;
        button.addEventListener("click", async () => {
          const reviewNote = window.prompt("Add an internal review note (optional, max 500 characters):");
          if (reviewNote === null) return;
          if (reviewNote.length > 500) { showToast("The note must be 500 characters or fewer."); return; }
          button.disabled = true;
          try {
            const { error: reviewError } = await supabase.rpc("admin_review_risk_flag", { p_flag_id: item.flag_id, p_decision: decision, p_review_note: reviewNote || null });
            if (reviewError) throw reviewError;
            showToast(decision === "reviewed" ? "Signal marked as reviewed." : "Signal escalated for moderator action.");
            await loadAdminRiskQueue(user);
    await loadAdminReportsQueue(user);
          } catch (error) { showToast(error.message || "Could not update the risk signal."); button.disabled = false; }
        });
        actions.append(button);
      }
      card.append(title,signal,count,when,note,actions); queue.append(card);
    }
  } catch (error) { console.error("Risk review queue:", error); status.textContent = "Risk review is unavailable until the development database migrations are applied."; queue.replaceChildren(); }
}
document.getElementById("refreshRiskQueue")?.addEventListener("click", async () => { const { data: { user } } = await supabase.auth.getUser(); await loadAdminRiskQueue(user); });

// ADMIN MEMBER REPORTS — private queue and moderator-only decisions.
async function loadAdminReportsQueue(user) {
  const status = document.getElementById("adminReportsStatus");
  const queue = document.getElementById("adminReportsQueue");
  if (!status || !queue) return;
  if (!user || !amoraVerificationAdmin) {
    status.textContent = "Administrator access required.";
    queue.replaceChildren();
    return;
  }
  try {
    const { data, error } = await supabase.rpc("admin_list_member_reports");
    if (error) throw error;
    queue.replaceChildren();
    status.textContent = data?.length ? data.length + " report(s) need review." : "No member reports are waiting for review.";
    for (const report of (data || [])) {
      const card = document.createElement("article");
      card.className = "admin-verification-card";
      const title = document.createElement("h3");
      title.textContent = report.reported_user_id ? (report.reported_display_name || report.reported_username || "Reported member") : "Anonymized report";
      const reporter = document.createElement("p");
      reporter.textContent = "Reported by: " + (report.reporter_display_name || report.reporter_username || "Amora member");
      const reason = document.createElement("p");
      reason.textContent = "Reason: " + report.reason.replaceAll("_", " ");
      const details = document.createElement("p");
      details.textContent = report.details || "No additional details supplied.";
      const when = document.createElement("small");
      when.textContent = "Submitted " + new Date(report.created_at).toLocaleString() + " · " + report.status;
      const actions = document.createElement("div");
      actions.className = "admin-verification-actions";
      for (const [decision, label] of [["reviewing", "Start review"], ["resolved", "Resolve"], ["dismissed", "Dismiss"]]) {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "btn " + (decision === "resolved" ? "primary" : "secondary");
        button.textContent = label;
        button.addEventListener("click", async () => {
          const note = window.prompt("Internal moderator note (optional, max 500 characters):");
          if (note === null) return;
          if (note.length > 500) { showToast("The note must be 500 characters or fewer."); return; }
          button.disabled = true;
          try {
            const { error: reviewError } = await supabase.rpc("admin_review_member_report", {
              p_report_id: report.report_id, p_status: decision, p_review_note: note || null
            });
            if (reviewError) throw reviewError;
            showToast("Report updated.");
            await loadAdminReportsQueue(user);
          } catch (error) {
            showToast(error.message || "Could not update this report.");
            button.disabled = false;
          }
        });
        actions.append(button);
      }
      card.append(title, reporter, reason, details, when, actions);
      queue.append(card);
    }
  } catch (error) {
    console.error("Member report moderation:", error);
    status.textContent = "Report moderation is unavailable until the development database migration is applied.";
    queue.replaceChildren();
  }
}
document.getElementById("refreshAdminReports")?.addEventListener("click", async () => {
  const { data: { user } } = await supabase.auth.getUser();
  await loadAdminReportsQueue(user);
});



async function searchAmoraAdminMembers(query) {
  const status = document.getElementById("amoraAdminMemberSearchStatus");
  const results = document.getElementById("amoraAdminMemberResults");
  if (!status || !results) return;
  results.replaceChildren();
  if (!amoraVerificationAdmin || !supabase) {
    status.textContent = "Administrator access required.";
    return;
  }
  const term = String(query || "").trim().replace(/^@/, "");
  if (term.length < 2) {
    status.textContent = "Enter at least two characters to search.";
    return;
  }
  status.textContent = "Searching profiles allowed by your administrator session…";
  try {
    const safeTerm = term.replace(/[,%()]/g, " ").trim();
    const { data, error } = await supabase.from("profiles")
      .select("id, username, display_name, country, avatar_url")
      .or("display_name.ilike.%" + safeTerm + "%,username.ilike.%" + safeTerm + "%")
      .order("display_name", { ascending: true })
      .limit(25);
    if (error) throw error;
    if (!data?.length) {
      status.textContent = "No matching profiles were returned. Database row-level security may limit which profiles are visible.";
      return;
    }
    status.textContent = data.length + " matching profile(s) returned · maximum 25.";
    for (const member of data) {
      const card = document.createElement("article");
      card.className = "admin-verification-card amora-admin-member-card";
      const heading = document.createElement("h3");
      heading.textContent = member.display_name || member.username || "Amora member";
      const handle = document.createElement("p");
      handle.textContent = member.username ? "@" + member.username.replace(/^@/, "") : "Username not set";
      const country = document.createElement("small");
      country.textContent = member.country || "Country not provided";
      card.append(heading, handle, country);
      results.append(card);
    }
  } catch (error) {
    console.error("Admin member lookup:", error);
    status.textContent = "Member lookup unavailable: " + (error.message || "check database permissions and migrations.");
  }
}
document.getElementById("amoraAdminMemberSearchForm")?.addEventListener("submit", event => {
  event.preventDefault();
  searchAmoraAdminMembers(document.getElementById("amoraAdminMemberSearch")?.value);
});


function formatAmoraKes(value) {
  const amount = Number(value || 0);
  return new Intl.NumberFormat("en-KE", { style: "currency", currency: "KES", maximumFractionDigits: 0 }).format(Number.isFinite(amount) ? amount : 0);
}
async function refreshAmoraAdminPayments() {
  const status = document.getElementById("amoraAdminPaymentsStatus");
  const wrap = document.getElementById("amoraAdminPaymentsTableWrap");
  if (!status || !wrap) return;
  if (!amoraVerificationAdmin || !supabase) { status.textContent = "Administrator access required."; return; }
  status.textContent = "Loading verified payment records…";
  try {
    const { data, error } = await supabase.rpc("admin_get_payment_overview");
    if (error) throw error;
    if (!data || typeof data !== "object") throw new Error("Payment reporting returned no data.");
    document.getElementById("amoraAdminRevenueAll").textContent = formatAmoraKes(data.all_time_successful_kes);
    document.getElementById("amoraAdminRevenueMonth").textContent = formatAmoraKes(data.month_successful_kes);
    document.getElementById("amoraAdminPaymentsSuccessful").textContent = String(data.successful_count ?? 0);
    document.getElementById("amoraAdminPaymentsPending").textContent = String(data.pending_count ?? 0);
    document.getElementById("amoraAdminPaymentsFailed").textContent = String(data.failed_count ?? 0);
    document.getElementById("amoraAdminPaymentsRefunded").textContent = String(data.refunded_count ?? 0);
    const table = document.createElement("table"); table.className = "amora-admin-payments-table";
    const thead = document.createElement("thead"), headRow = document.createElement("tr");
    ["Member","Plan","Amount","Status","Date"].forEach(label => { const th=document.createElement("th"); th.textContent=label; headRow.append(th); });
    thead.append(headRow);
    const tbody = document.createElement("tbody");
    for (const item of (Array.isArray(data.recent_payments) ? data.recent_payments : [])) {
      const tr=document.createElement("tr");
      const values=[
        item.display_name || (item.username ? "@"+item.username : "Amora member"),
        String(item.plan || "").toUpperCase(),
        formatAmoraKes(item.amount_kes),
        String(item.status || "unknown").replace(/_/g," "),
        item.created_at && !Number.isNaN(new Date(item.created_at).getTime()) ? new Date(item.created_at).toLocaleDateString("en-KE",{day:"2-digit",month:"short",year:"numeric"}) : "—"
      ];
      values.forEach(value=>{const td=document.createElement("td");td.textContent=String(value);tr.append(td);});
      tbody.append(tr);
    }
    table.append(thead,tbody); wrap.replaceChildren(table);
    if (!tbody.children.length) { const empty=document.createElement("p");empty.className="fine";empty.textContent="No membership transactions have been recorded yet.";wrap.append(empty); }
    status.textContent="Report refreshed. Revenue includes successful membership payments only.";
  } catch(error) {
    console.error("Admin payment report:",error);
    status.textContent="Payment report unavailable: "+(error.message || "apply the staged reporting migration in the development database.");
  }
}
document.getElementById("refreshAmoraAdminPayments")?.addEventListener("click",refreshAmoraAdminPayments);


async function refreshAmoraAdminSupport(prefix="amoraAdmin") {
  const status=document.getElementById(prefix+"SupportStatus");
  const queue=document.getElementById(prefix+"SupportQueue");
  const filter=document.getElementById(prefix+"SupportFilter");
  if(!status||!queue) return;
  const canAccess = amoraVerificationAdmin || (prefix==="amoraStaff" && amoraStaffPermissions.includes("support"));
  if(!canAccess||!supabase){status.textContent="Support permission required.";queue.replaceChildren();return;}
  status.textContent="Loading private support tickets…";queue.replaceChildren();
  try{
    const {data,error}=await supabase.rpc("admin_list_support_tickets",{p_status:filter?.value||"all"});
    if(error) throw error;
    if(!Array.isArray(data)||!data.length){status.textContent="No support tickets in this view.";return;}
    status.textContent=data.length+" ticket(s) loaded (maximum 100).";
    for(const ticket of data){
      const card=document.createElement("article");card.className="admin-verification-card amora-admin-support-ticket";
      const heading=document.createElement("h3");heading.textContent=ticket.subject||"Support request";
      const meta=document.createElement("p");meta.className="fine";
      meta.textContent=(ticket.member_display_name||ticket.member_username||"Amora member")+" · "+String(ticket.category||"other")+" · "+String(ticket.ticket_status||"open").replace(/_/g," ");
      const date=document.createElement("small");const dt=new Date(ticket.created_at);date.textContent="Received "+(Number.isNaN(dt.getTime())?"date unavailable":dt.toLocaleString());
      const message=document.createElement("p");message.className="amora-admin-support-message";message.textContent=ticket.message||"";
      const replyLabel=document.createElement("label");replyLabel.textContent="Staff reply";
      const reply=document.createElement("textarea");reply.rows=3;reply.maxLength=3000;reply.placeholder="Write a helpful, respectful reply…";reply.value=ticket.staff_reply||"";
      const statusLabel=document.createElement("label");statusLabel.textContent="Update ticket status";
      const state=document.createElement("select");
      [["open","Open"],["in_progress","In progress"],["resolved","Resolved"],["closed","Closed"]].forEach(([value,label])=>{const option=document.createElement("option");option.value=value;option.textContent=label;state.append(option);});
      state.value=ticket.ticket_status||"open";
      const save=document.createElement("button");save.type="button";save.className="btn primary";save.textContent="Send reply & save";
      const result=document.createElement("p");result.className="verification-status";result.setAttribute("role","status");
      save.addEventListener("click",async()=>{
        if(!amoraVerificationAdmin && !amoraStaffPermissions.includes("support"))return;
        const text=reply.value.trim();
        if(text.length<2){result.textContent="Please write a reply before saving.";return;}
        save.disabled=true;result.textContent="Saving securely…";
        try{
          const {error:saveError}=await supabase.rpc("admin_reply_support_ticket",{p_ticket_id:ticket.ticket_id,p_reply:text,p_status:state.value});
          if(saveError)throw saveError;
          result.textContent="Reply saved and ticket status updated.";
          showToast("Support reply saved.");
        }catch(err){console.error("Admin support reply:",err);result.textContent="Could not save reply: "+(err.message||"check admin support migration.");}
        finally{save.disabled=false;}
      });
      card.append(heading,meta,date,message,replyLabel,reply,statusLabel,state,save,result);queue.append(card);
    }
  }catch(error){console.error("Admin support inbox:",error);status.textContent="Support inbox unavailable: "+(error.message||"apply the staged support admin migration in development.");}
}
document.getElementById("refreshAmoraAdminSupport")?.addEventListener("click",()=>refreshAmoraAdminSupport("amoraAdmin"));
document.getElementById("amoraAdminSupportFilter")?.addEventListener("change",()=>refreshAmoraAdminSupport("amoraAdmin"));
document.getElementById("refreshAmoraStaffSupport")?.addEventListener("click",()=>refreshAmoraAdminSupport("amoraStaff"));
document.getElementById("amoraStaffSupportFilter")?.addEventListener("change",()=>refreshAmoraAdminSupport("amoraStaff"));

// ADMIN DASHBOARD OVERVIEW — counts come only from existing administrator RPCs.
async function refreshAmoraAdminOverview() {
  const status = document.getElementById("amoraAdminOverviewStatus");
  const reportCount = document.getElementById("amoraAdminReportCount");
  const identityCount = document.getElementById("amoraAdminIdentityCount");
  const riskCount = document.getElementById("amoraAdminRiskCount");
  if (!status || !reportCount || !identityCount || !riskCount) return;
  if (!amoraVerificationAdmin || !supabase) {
    status.textContent = "Administrator access required.";
    reportCount.textContent = identityCount.textContent = riskCount.textContent = "—";
    return;
  }
  status.textContent = "Refreshing secure platform queues…";
  try {
    const [reports, identities, risks] = await Promise.all([
      supabase.rpc("admin_list_member_reports"),
      supabase.rpc("admin_list_verification_requests"),
      supabase.rpc("admin_list_risk_flags")
    ]);
    const failure = [reports, identities, risks].find(result => result.error);
    if (failure) throw failure.error;
    reportCount.textContent = String(reports.data?.filter(item => !["resolved", "dismissed"].includes(item.status)).length ?? 0);
    identityCount.textContent = String(identities.data?.length ?? 0);
    riskCount.textContent = String(risks.data?.length ?? 0);
    status.textContent = "Overview refreshed · " + new Date().toLocaleTimeString();
  } catch (error) {
    status.textContent = "Some overview data is unavailable: " + (error.message || "administrator data could not be loaded.");
    reportCount.textContent = identityCount.textContent = riskCount.textContent = "—";
  }
}
document.getElementById("refreshAmoraAdminOverview")?.addEventListener("click", refreshAmoraAdminOverview);

// ADMIN IDENTITY VERIFICATION — access is granted only by the database RPC.
async function loadAdminVerification(user) {
  const entry = document.getElementById("adminVerificationEntry");
  const status = document.getElementById("adminVerificationStatus");
  const queue = document.getElementById("adminVerificationQueue");
  if (entry) entry.hidden = true;
  const dashboardNav = document.getElementById("amoraAdminDashboardNav");
  if (dashboardNav) dashboardNav.hidden = true;
  amoraVerificationAdmin = false;
  if (!user || !supabase) { if (queue) queue.replaceChildren(); const riskQueue = document.getElementById("adminRiskQueue"); if (riskQueue) riskQueue.replaceChildren(); const riskStatus = document.getElementById("adminRiskStatus"); if (riskStatus) riskStatus.textContent = "Administrator access required."; return; }
  try {
    const { data, error } = await supabase.rpc("admin_list_verification_requests");
    if (error) {
      if (status) status.textContent = "Administrator access is not enabled for this account.";
      if (queue) queue.replaceChildren();
      return;
    }
    amoraVerificationAdmin = true;
    if (entry) entry.hidden = false;
    if (dashboardNav) dashboardNav.hidden = false;
    await refreshAmoraAdminOverview();
    await refreshAmoraAdminPayments();
    await refreshAmoraAdminSupport();
    await loadAmoraAdminStaff();
    await loadAmoraStaffAudit();
    await loadAmoraGlobalSettings();
    await loadAdminRiskQueue(user);
    if (!queue || !status) return;
    status.textContent = data?.length ? data.length + " request(s) awaiting review." : "No pending verification requests.";
    queue.replaceChildren();
    for (const request of (data || [])) {
      const card = document.createElement("article");
      card.className = "admin-verification-card";
      const heading = document.createElement("h3");
      heading.textContent = request.member_display_name || request.member_username || "Amora member";
      const handle = document.createElement("p");
      handle.textContent = request.member_username ? "@" + request.member_username.replace(/^@/, "") : "Member profile";
      const submitted = document.createElement("small");
      submitted.textContent = "Submitted " + new Date(request.submitted_at).toLocaleString();
      const image = document.createElement("img");
      image.alt = "Private verification selfie submitted for review";
      image.loading = "lazy";
      const { data: signed, error: imageError } = await supabase.storage.from("verification-selfies").createSignedUrl(request.selfie_path, 90);
      if (!imageError && signed?.signedUrl) image.src = signed.signedUrl;
      else image.alt = "Selfie preview unavailable. Check administrator storage permissions.";
      const actions = document.createElement("div");
      actions.className = "admin-verification-actions";
      for (const decision of ["approved", "rejected"]) {
        const button = document.createElement("button");
        button.type = "button";
        button.className = decision === "approved" ? "btn primary" : "btn secondary";
        button.textContent = decision === "approved" ? "Approve" : "Reject";
        button.addEventListener("click", async () => {
          if (!amoraVerificationAdmin) return;
          const note = decision === "rejected" ? window.prompt("Optional reason for rejection (max 500 characters):") : null;
          if (decision === "rejected" && note === null) return;
          if (note && note.length > 500) { showToast("The review note must be 500 characters or fewer."); return; }
          button.disabled = true;
          try {
            const { error: reviewError } = await supabase.rpc("admin_review_verification_request", {
              p_request_id: request.request_id, p_decision: decision, p_review_note: note || null
            });
            if (reviewError) throw reviewError;
            showToast(decision === "approved" ? "Member verified." : "Verification request rejected.");
            await loadAdminVerification(user);
          } catch (error) {
            showToast(error.message || "Could not review this request.");
            button.disabled = false;
          }
        });
        actions.append(button);
      }
      card.append(heading, handle, submitted, image, actions);
      queue.append(card);
    }
  } catch (error) {
    console.error("Admin verification queue:", error);
    if (status) status.textContent = "Could not load the review queue. Confirm the development database migrations are applied.";
  }
}
document.getElementById("refreshVerificationQueue")?.addEventListener("click", async () => {
  const { data: { user } } = await supabase.auth.getUser();
  await loadAdminVerification(user);
});

// AMORA MEMBER PROFILE

async function loadMyProfile(user) {
  const form = document.getElementById("profileForm");
  if (!form || !user || !supabase) return;

  try {
    const { data, error } = await supabase
      .from("profiles")
      .select("display_name, username, bio, country, visibility, is_discoverable, avatar_url")
      .eq("id", user.id)
      .maybeSingle();

    if (error) throw error;

    if (!data) {
      showToast("Your profile is being prepared. Please try again shortly.");
      return;
    }

    document.getElementById("profileDisplayName").value =
      data.display_name || "";

    document.getElementById("profileUsername").value =
      data.username || "";

    document.getElementById("profileBio").value =
      data.bio || "";

    document.getElementById("profileCountry").value =
      data.country || "";

    document.getElementById("profileVisibility").value =
      data.visibility || "public";

    document.getElementById("profileDiscoverable").checked =
      data.is_discoverable !== false;
    const { data: matchProfile, error: matchProfileError } = await supabase
      .from("member_match_profiles")
      .select("relationship_intention, preferred_intentions, interests, lifestyle_tags, personality_answers, gender, birth_date, preferred_genders")
      .eq("user_id", user.id)
      .maybeSingle();
    if (matchProfileError) console.warn("Compatibility profile is not available until its migration is applied:", matchProfileError.message);
    const signupBirthDate = typeof user.user_metadata?.date_of_birth === "string" &&
      /^\d{4}-\d{2}-\d{2}$/.test(user.user_metadata.date_of_birth)
      ? user.user_metadata.date_of_birth : "";
    if (!matchProfileError && signupBirthDate && !matchProfile?.birth_date) {
      const birthDateSync = matchProfile
        ? await supabase.from("member_match_profiles").update({ birth_date: signupBirthDate }).eq("user_id", user.id)
        : await supabase.from("member_match_profiles").insert({ user_id: user.id, birth_date: signupBirthDate });
      if (birthDateSync.error) console.warn("Signup date of birth could not be copied into the compatibility profile:", birthDateSync.error.message);
    }
    document.getElementById("matchIntention").value = matchProfile?.relationship_intention || "";
    const { data: publicDetails } = await supabase.from("member_profile_public_details").select("*").eq("user_id", user.id).maybeSingle();
    document.getElementById("profileFavoriteMusic").value = publicDetails?.favorite_music || "";
    document.getElementById("profileEducation").value = publicDetails?.education || "";
    document.getElementById("profileOccupation").value = publicDetails?.occupation || "";
    document.getElementById("profileLanguages").value = (publicDetails?.languages || []).join(", ");
    document.getElementById("profilePromptOne").value = publicDetails?.prompt_one || "";
    document.getElementById("profilePromptOneAnswer").value = publicDetails?.prompt_one_answer || "";
    document.getElementById("profilePromptTwo").value = publicDetails?.prompt_two || "";
    document.getElementById("profilePromptTwoAnswer").value = publicDetails?.prompt_two_answer || "";
    await renderOwnProfileGallery(user.id);

    document.getElementById("matchGender").value = matchProfile?.gender || "";
    document.getElementById("matchBirthDate").value = matchProfile?.birth_date || signupBirthDate || "";
    const preferredGenders = matchProfile?.preferred_genders || ["male", "female", "nonbinary"];
    [...document.getElementById("matchPreferredGenders").options].forEach(option => {
      option.selected = preferredGenders.includes(option.value);
    });
    const preferred = matchProfile?.preferred_intentions || ["serious", "casual"];
    document.getElementById("matchSeekSerious").checked = preferred.includes("serious");
    document.getElementById("matchSeekCasual").checked = preferred.includes("casual");
    document.getElementById("matchInterests").value = (matchProfile?.interests || []).join(", ");
    renderAmoraInterestPicker();
    document.getElementById("matchLifestyle").value = (matchProfile?.lifestyle_tags || []).join(", ");
    const answers = matchProfile?.personality_answers || {};
    document.getElementById("matchWeekend").value = answers.weekend || "";
    document.getElementById("matchCommunication").value = answers.communication || "";
    document.getElementById("matchPace").value = answers.pace || "";


    const headingName = document.getElementById("profileDisplayNameHeading");
    const headingUsername = document.getElementById("profileUsernameHeading");

    if (headingName) {
      headingName.textContent = data.display_name || "Your Display Name";
    }

    if (headingUsername) {
      headingUsername.textContent = data.username
        ? "@" + data.username.replace(/^@/, "")
        : "@yourusername";
    }

    const photoPreview = document.getElementById("profilePhotoPreview");
    const photoPlaceholder = document.querySelector(".profile-avatar-placeholder");

    if (photoPreview && data.avatar_url) {
      photoPreview.src = data.avatar_url;
      photoPreview.style.display = "block";
      if (photoPlaceholder) photoPlaceholder.style.display = "none";
    } else {
      if (photoPreview) photoPreview.style.display = "none";
      if (photoPlaceholder) photoPlaceholder.style.display = "block";
    }

    // Show the member's selected skin on their own profile photo as well as Discover cards.
    const profileFrame = document.querySelector(".profile-avatar-frame");
    if (profileFrame) {
      profileFrame.querySelectorAll(".avatar-skin-overlay").forEach(node => node.remove());
      const { data: ownSkinSelection, error: ownSkinError } = await supabase
        .from("profile_skin_selections").select("skin_id").eq("user_id", user.id).maybeSingle();
      if (ownSkinError) console.warn("Your profile skin could not be loaded:", ownSkinError.message);
      const ownSkinId = ownSkinSelection?.skin_id || "classic-crown";
      const skinPreview = createMemberAvatar(data, ownSkinId);
      const skinOverlay = skinPreview.querySelector(".avatar-skin-overlay");
      if (skinOverlay) {
        skinOverlay.style.position = "absolute";
        skinOverlay.style.inset = "0";
        skinOverlay.style.width = "100%";
        skinOverlay.style.height = "100%";
        skinOverlay.style.pointerEvents = "none";
        skinOverlay.style.zIndex = "2";
        profileFrame.append(skinOverlay);
      }
    }

  } catch (error) {
    console.error("Profile loading error:", error);
    showToast("Could not load your profile.");
  }
}


// AMORA WEBRTC CALLS — peer-to-peer media with private matched-chat signaling.
let activeChatPartnerId = null;
let amoraCallChannel = null, amoraCallPeer = null, amoraLocalStream = null, amoraRemoteStream = null;
let amoraCallMode = null, amoraCallRole = null, amoraPendingOffer = null, amoraPendingCandidates = [];
let amoraCallTimer = null, amoraCallChannelReady = false, amoraCallUserId = null;
let amoraCallRecoveryTimer = null;
let amoraCallPartnerId = null, amoraCallChannelTopic = null;
let amoraCallContextType = null, amoraCallContextId = null;
let amoraCallChannelReconnectTimer = null, amoraCallChannelReconnectAttempts = 0;

function ensureAmoraCallUi() {
  const actions = document.querySelector(".amora-chat-header .chat-header-actions");
  const chatWindow = document.getElementById("chatWindow");
  if (!actions || !chatWindow) return;
  const addHeaderButton = (id, label, title, handler) => {
    if (document.getElementById(id)) return;
    const button = document.createElement("button");
    button.type = "button"; button.id = id; button.className = "amora-call-header-button";
    button.textContent = label; button.title = title; button.setAttribute("aria-label", title);
    button.addEventListener("click", handler); actions.insertBefore(button, actions.firstChild);
  };
  addHeaderButton("amoraAudioCallButton", "☎", "Start voice call", () => startAmoraCall("audio"));
  addHeaderButton("amoraVideoCallButton", "▣", "Start video call", () => startAmoraCall("video"));
  if (document.getElementById("amoraCallStage")) return;
  const stage = document.createElement("section");
  stage.id = "amoraCallStage"; stage.className = "amora-call-stage"; stage.hidden = true;
  stage.setAttribute("aria-label", "Amora call");
  stage.innerHTML = `
    <div class="amora-call-stage-head"><strong id="amoraCallStatus">Connecting call…</strong><button type="button" id="amoraCallCloseButton" aria-label="End call">×</button></div>
    <div class="amora-call-video-area"><video id="amoraRemoteVideo" autoplay playsinline></video><video id="amoraLocalVideo" autoplay playsinline muted></video><audio id="amoraRemoteAudio" autoplay></audio></div>
    <div id="amoraIncomingCallActions" class="amora-call-controls" hidden><button type="button" id="amoraAcceptCallButton" class="amora-call-accept">Accept</button><button type="button" id="amoraDeclineCallButton" class="amora-call-decline">Decline</button></div>
    <div id="amoraActiveCallActions" class="amora-call-controls" hidden><button type="button" id="amoraEndCallButton" class="amora-call-decline">End call</button></div>`;
  chatWindow.append(stage);
  document.getElementById("amoraCallCloseButton")?.addEventListener("click", () => endAmoraCall(true));
  document.getElementById("amoraEndCallButton")?.addEventListener("click", () => endAmoraCall(true));
  document.getElementById("amoraAcceptCallButton")?.addEventListener("click", acceptAmoraCall);
  document.getElementById("amoraDeclineCallButton")?.addEventListener("click", declineAmoraCall);
}
function setAmoraCallStatus(message) { const node=document.getElementById("amoraCallStatus"); if(node) node.textContent=message; }
function showAmoraCallStage(message, incoming=false, active=false) {
  ensureAmoraCallUi();
  const stage=document.getElementById("amoraCallStage"); if(stage) stage.hidden=false;
  setAmoraCallStatus(message);
  const incomingActions=document.getElementById("amoraIncomingCallActions");
  const activeActions=document.getElementById("amoraActiveCallActions");
  if(incomingActions) incomingActions.hidden=!incoming;
  if(activeActions) activeActions.hidden=!active;
}
function hideAmoraCallStage() {
  const stage=document.getElementById("amoraCallStage"); if(stage) stage.hidden=true;
  ["amoraRemoteVideo","amoraLocalVideo","amoraRemoteAudio"].forEach(id=>{
    const media=document.getElementById(id);
    if(media){ media.pause?.(); media.srcObject=null; }
  });
}
function scheduleAmoraCallChannelReconnect(conversationId,user,failedChannel) {
  if(amoraCallChannelReconnectTimer) clearTimeout(amoraCallChannelReconnectTimer);
  const delay=Math.min(20000,1000*(2**Math.min(amoraCallChannelReconnectAttempts,4)));
  amoraCallChannelReconnectAttempts+=1;
  if(amoraCallPeer||amoraPendingOffer) setAmoraCallStatus("Call signaling interrupted. Reconnecting…");
  amoraCallChannelReconnectTimer=setTimeout(async()=>{
    amoraCallChannelReconnectTimer=null;
    if(activeConversationId!==conversationId||activeChatPartnerId==null||amoraCallUserId!==user.id)return;
    if(failedChannel&&amoraCallChannel===failedChannel){
      amoraCallChannel=null;
      amoraCallChannelReady=false;
      try{await supabase.removeChannel(failedChannel);}catch(error){console.warn("Could not remove interrupted call channel:",error);}
    }
    try{
      await setupAmoraCallChannel(conversationId,user);
      if(amoraCallPeer||amoraPendingOffer) setAmoraCallStatus("Call signaling restored. Checking media connection…");
    }catch(error){
      console.warn("Call signaling recovery attempt failed:",error.message);
      if(activeConversationId===conversationId&&amoraCallChannel===null){
        scheduleAmoraCallChannelReconnect(conversationId,user,null);
      }
    }
  },delay);
}
async function setupAmoraCallChannel(conversationId,user,partnerId=activeChatPartnerId,topicPrefix="amora-call") {
  const topic = `${topicPrefix}:${conversationId}`;
  if(amoraCallChannel&&amoraCallChannelReady&&amoraCallChannelTopic===topic) return;
  if(amoraCallChannel) {
    const stale=amoraCallChannel;
    amoraCallChannel=null;
    try{await supabase.removeChannel(stale);}catch(error){console.warn("Could not clear stale call channel:",error);}
  }
  amoraCallUserId=user.id;
  amoraCallPartnerId=partnerId;
  amoraCallContextType = topicPrefix === "amora-speed-date" ? "speed_date" : "conversation";
  amoraCallContextId = conversationId;
  amoraCallChannelTopic=topic;
  const channel=supabase.channel(topic,{config:{private:true}});
  amoraCallChannel=channel;
  channel.on("broadcast",{event:"call-signal"},async({payload})=>{
    if(amoraCallChannel!==channel||!payload||payload.to!==amoraCallUserId||payload.from!==amoraCallPartnerId)return;
    try {
      if(payload.type==="offer"){
        if(amoraCallPeer||amoraPendingOffer){await sendAmoraCallSignal("busy");return;}
        amoraCallMode=payload.mode==="video"?"video":"audio"; amoraCallRole="receiver";
        amoraPendingOffer=payload.description;
        showAmoraCallStage(`Incoming ${amoraCallMode} call`,true,false);
      } else if(payload.type==="answer"&&amoraCallPeer&&amoraCallRole==="caller"){
        await amoraCallPeer.setRemoteDescription(new RTCSessionDescription(payload.description));
        await flushAmoraIceCandidates(); clearTimeout(amoraCallTimer);
        showAmoraCallStage("Call connected",false,true);
      } else if(payload.type==="ice-candidate"&&payload.candidate){
        const candidate=new RTCIceCandidate(payload.candidate);
        if(amoraCallPeer?.remoteDescription) await amoraCallPeer.addIceCandidate(candidate);
        else amoraPendingCandidates.push(candidate);
      } else if(payload.type==="reject"){showToast("Your call was declined.");await finishAmoraCallLocal();if(amoraSpeedDateSession)await finishAmoraSpeedDateDecision();}
      else if(payload.type==="end"){showToast("The other member ended the call.");await finishAmoraCallLocal();if(amoraSpeedDateSession)await finishAmoraSpeedDateDecision();}
      else if(payload.type==="busy"){showToast("This member is already on another call.");await finishAmoraCallLocal();if(amoraSpeedDateSession)await finishAmoraSpeedDateDecision();}
    } catch(error){console.error("Amora call signal error:",error);showToast("The call could not connect. Please try again.");await finishAmoraCallLocal();}
  });
  try {
    await new Promise((resolve,reject)=>{
      const timeout=setTimeout(()=>reject(new Error("Secure call connection timed out.")),10000);
      channel.subscribe(status=>{
        if(amoraCallChannel!==channel)return;
        if(status==="SUBSCRIBED"){
          clearTimeout(timeout);
          amoraCallChannelReady=true;
          amoraCallChannelReconnectAttempts=0;
          if(amoraCallChannelReconnectTimer){clearTimeout(amoraCallChannelReconnectTimer);amoraCallChannelReconnectTimer=null;}
          resolve();
        } else if(["CHANNEL_ERROR","TIMED_OUT","CLOSED"].includes(status)){
          amoraCallChannelReady=false;
          clearTimeout(timeout);
          if(topicPrefix==="amora-call"&&(amoraCallPeer||amoraPendingOffer)) scheduleAmoraCallChannelReconnect(conversationId,user,channel);
          reject(new Error("Secure call connection is unavailable."));
        }
      });
    });
  } catch(error) {
    if(amoraCallChannel===channel){
      amoraCallChannel=null;
      amoraCallChannelReady=false;
      try{await supabase.removeChannel(channel);}catch(removeError){console.warn("Call channel cleanup failed:",removeError);}
    }
    throw error;
  }
}
async function sendAmoraCallSignal(type,extra={}) {
  if(!amoraCallChannel||!amoraCallChannelReady||!amoraCallPartnerId||!amoraCallUserId)throw new Error("The secure call channel is not ready.");
  const result=await amoraCallChannel.send({type:"broadcast",event:"call-signal",payload:{type,from:amoraCallUserId,to:amoraCallPartnerId,...extra}});
  if(result!=="ok")throw new Error("Call signal could not be delivered.");
}
// TURN credentials are short-lived and fetched only for an authenticated member.
// If the TURN service is not configured yet, calls retain the existing STUN-only fallback.
const AMORA_STUN_FALLBACK = [
  {urls:"stun:stun.cloudflare.com:3478"},
  {urls:"stun:stun.l.google.com:19302"},
  {urls:"stun:stun1.l.google.com:19302"}
];
let amoraIceServers = AMORA_STUN_FALLBACK;
async function refreshAmoraIceServers() {
  amoraIceServers = AMORA_STUN_FALLBACK;
  if (!supabase?.functions?.invoke || !amoraCallContextType || !amoraCallContextId || !amoraCallPartnerId) return false;
  try {
    const {data,error} = await supabase.functions.invoke("amora-turn-credentials", {
      body: {
        contextType: amoraCallContextType,
        contextId: amoraCallContextId,
        partnerId: amoraCallPartnerId
      }
    });
    if (error) throw error;
    if (!Array.isArray(data?.iceServers) || !data.iceServers.length) {
      throw new Error("TURN service returned no ICE servers.");
    }
    amoraIceServers = data.iceServers;
    return true;
  } catch (error) {
    console.info("Amora TURN relay is not available; using STUN fallback.", error?.message || error);
    return false;
  }
}
function createAmoraCallPeer() {
  const peer=new RTCPeerConnection({iceServers:amoraIceServers});
  peer.onicecandidate=event=>{
    if(event.candidate)sendAmoraCallSignal("ice-candidate",{candidate:event.candidate.toJSON()}).catch(error=>console.warn("Call candidate not sent:",error.message));
  };
  peer.ontrack=event=>{
    amoraRemoteStream=event.streams[0]||new MediaStream([event.track]);
    const video=document.getElementById("amoraRemoteVideo"),audio=document.getElementById("amoraRemoteAudio");
    if(amoraCallMode==="video"&&video){video.srcObject=amoraRemoteStream;video.hidden=false;if(audio)audio.srcObject=null;}
    else if(audio){audio.srcObject=amoraRemoteStream;if(video)video.hidden=true;}
  };
  peer.onconnectionstatechange=()=>{
    if(peer.connectionState==="connected"){
      clearTimeout(amoraCallTimer);amoraCallTimer=null;
      clearTimeout(amoraCallRecoveryTimer);amoraCallRecoveryTimer=null;
      showAmoraCallStage("Call connected",false,true);
    } else if(peer.connectionState==="disconnected"){
      setAmoraCallStatus("Connection interrupted. Checking the network…");
      clearTimeout(amoraCallRecoveryTimer);
      amoraCallRecoveryTimer=setTimeout(()=>{
        if(amoraCallPeer===peer&&peer.connectionState==="disconnected"){
          setAmoraCallStatus("Still reconnecting. Check your internet connection; if the call does not recover, end it and try again.");
        }
      },12000);
    } else if(peer.connectionState==="failed"){
      clearTimeout(amoraCallRecoveryTimer);amoraCallRecoveryTimer=null;
      setAmoraCallStatus("Call connection failed. End the call and try again on a different network.");
      showToast("Call connection failed. Some networks require a TURN relay, which is not configured yet.");
    }
  };
  return peer;
}
async function acquireAmoraCallMedia(mode) {
  if(!navigator.mediaDevices?.getUserMedia)throw new Error("This browser does not support voice/video calling.");
  amoraLocalStream=await navigator.mediaDevices.getUserMedia({audio:true,video:mode==="video"?{facingMode:"user",width:{ideal:640},height:{ideal:480}}:false});
  const local=document.getElementById("amoraLocalVideo");
  const remote=document.getElementById("amoraRemoteVideo");
  if(local){local.srcObject=mode==="video"?amoraLocalStream:null;local.hidden=mode!=="video";}
  if(remote)remote.hidden=mode!=="video";
}
async function flushAmoraIceCandidates() {
  if(!amoraCallPeer?.remoteDescription)return;
  for(const candidate of amoraPendingCandidates.splice(0))await amoraCallPeer.addIceCandidate(candidate);
}
async function startAmoraCall(mode,options={}) {
  const channelId=options.channelId||activeConversationId;
  const partnerId=options.partnerId||activeChatPartnerId;
  const topicPrefix=options.topicPrefix||"amora-call";
  if(!channelId||!partnerId||!amoraCallUserId){showToast("Open a matched conversation or an active Speed Date before calling.");return;}
  if(amoraCallPeer||amoraPendingOffer){showToast("A call is already active.");return;}
  if(!window.isSecureContext){showToast("Calls require a secure HTTPS connection.");return;}
  try {
    ensureAmoraCallUi();
    await setupAmoraCallChannel(channelId,{id:amoraCallUserId},partnerId,topicPrefix);
    await refreshAmoraIceServers();
    amoraCallMode=mode;amoraCallRole="caller";
    await acquireAmoraCallMedia(mode);
    amoraCallPeer=createAmoraCallPeer();
    amoraLocalStream.getTracks().forEach(track=>amoraCallPeer.addTrack(track,amoraLocalStream));
    const offer=await amoraCallPeer.createOffer();await amoraCallPeer.setLocalDescription(offer);
    showAmoraCallStage("Calling… waiting for the other member",false,true);
    await sendAmoraCallSignal("offer",{mode,description:amoraCallPeer.localDescription.toJSON()});
    amoraCallTimer=setTimeout(()=>{showToast("No answer. Call ended.");endAmoraCall(true);},35000);
  } catch(error){console.error("Amora call start error:",error);showToast(error.message||"Could not start the call.");await finishAmoraCallLocal();if(amoraSpeedDateSession)await finishAmoraSpeedDateDecision();}
}
async function acceptAmoraCall() {
  if(!amoraPendingOffer||amoraCallRole!=="receiver")return;
  try {
    await refreshAmoraIceServers();
    await acquireAmoraCallMedia(amoraCallMode);amoraCallPeer=createAmoraCallPeer();
    amoraLocalStream.getTracks().forEach(track=>amoraCallPeer.addTrack(track,amoraLocalStream));
    await amoraCallPeer.setRemoteDescription(new RTCSessionDescription(amoraPendingOffer));
    await flushAmoraIceCandidates();
    const answer=await amoraCallPeer.createAnswer();await amoraCallPeer.setLocalDescription(answer);
    await sendAmoraCallSignal("answer",{description:amoraCallPeer.localDescription.toJSON()});
    amoraPendingOffer=null;showAmoraCallStage("Connecting…",false,true);
  } catch(error){console.error("Amora call accept error:",error);showToast(error.message||"Could not accept the call.");await finishAmoraCallLocal();if(amoraSpeedDateSession)await finishAmoraSpeedDateDecision();}
}
async function declineAmoraCall(){try{await sendAmoraCallSignal("reject");}catch(error){console.warn(error);}await finishAmoraCallLocal();if(amoraSpeedDateSession)await finishAmoraSpeedDateDecision();}
async function finishAmoraCallLocal() {
  clearTimeout(amoraCallTimer);amoraCallTimer=null;
  clearTimeout(amoraCallRecoveryTimer);amoraCallRecoveryTimer=null;
  if(amoraCallPeer){amoraCallPeer.ontrack=null;amoraCallPeer.onicecandidate=null;amoraCallPeer.onconnectionstatechange=null;amoraCallPeer.close();amoraCallPeer=null;}
  if(amoraLocalStream){amoraLocalStream.getTracks().forEach(track=>track.stop());amoraLocalStream=null;}
  amoraRemoteStream=null;amoraCallMode=null;amoraCallRole=null;amoraPendingOffer=null;amoraPendingCandidates=[];
  hideAmoraCallStage();
}
async function endAmoraCall(notify=true) {
  if(notify&&amoraCallChannel){try{await sendAmoraCallSignal(amoraCallRole==="receiver"&&amoraPendingOffer?"reject":"end");}catch(error){console.warn(error);}}
  await finishAmoraCallLocal();
  if(amoraSpeedDateSession) await finishAmoraSpeedDateDecision();
}

let amoraSpeedDateSession = null;
let amoraSpeedDatePollTimer = null;
let amoraSpeedDateCountdown = null;
let amoraSpeedDateStartReadyAt = 0;
function stopAmoraSpeedDatePolling(){
  if(amoraSpeedDatePollTimer){clearTimeout(amoraSpeedDatePollTimer);amoraSpeedDatePollTimer=null;}
}
function stopAmoraSpeedDateCountdown(){
  if(amoraSpeedDateCountdown){clearInterval(amoraSpeedDateCountdown);amoraSpeedDateCountdown=null;}
}
function showAmoraSpeedDateDecision(){
  if(!amoraSpeedDateSession)return;
  stopAmoraSpeedDateCountdown();
  const decision=document.getElementById("amoraSpeedDateDecision");
  const start=document.getElementById("amoraSpeedDateStartVideo");
  const status=document.getElementById("amoraSpeedDateStatus");
  if(decision)decision.hidden=false;
  if(start)start.hidden=true;
  if(status)status.textContent="Your speed date has ended. Choose Like or Pass. A match is created only if you both Like.";
}
async function finishAmoraSpeedDateDecision(){
  if(!amoraSpeedDateSession)return;
  const {error}=await supabase.rpc("finish_amora_speed_date",{p_session_id:amoraSpeedDateSession.session_id});
  if(error){showToast(error.message||"Could not finish the speed date.");return;}
  const {data:authData}=await supabase.auth.getUser();
  await refreshAmoraSpeedDateStatus(authData?.user||null);
}
function startAmoraSpeedDateCountdown(endsAt){
  stopAmoraSpeedDateCountdown();
  const status=document.getElementById("amoraSpeedDateStatus");
  const tick=()=>{
    const seconds=Math.max(0,Math.ceil((new Date(endsAt).getTime()-Date.now())/1000));
    if(status)status.textContent=`Video date in progress · ${Math.floor(seconds/60)}:${String(seconds%60).padStart(2,"0")} remaining`;
    if(seconds<=0){
      stopAmoraSpeedDateCountdown();
      endAmoraCall(true).catch(error=>console.warn("Could not finish timed speed date:",error));
    }
  };
  tick();
  amoraSpeedDateCountdown=setInterval(tick,1000);
}
function scheduleAmoraSpeedDatePoll(user){
  stopAmoraSpeedDatePolling();
  amoraSpeedDatePollTimer=setTimeout(()=>refreshAmoraSpeedDateStatus(user).catch(error=>{
    console.warn("Speed date status refresh failed:",error);
    scheduleAmoraSpeedDatePoll(user);
  }),2500);
}
async function refreshAmoraSpeedDateStatus(user){
  if(!user)return;
  const status=document.getElementById("amoraSpeedDateStatus");
  const join=document.getElementById("amoraSpeedDateJoin");
  const leave=document.getElementById("amoraSpeedDateLeave");
  const start=document.getElementById("amoraSpeedDateStartVideo");
  const decision=document.getElementById("amoraSpeedDateDecision");
  const like=document.getElementById("amoraSpeedDateLike");
  const pass=document.getElementById("amoraSpeedDatePass");
  if(!status||!join||!leave||!start||!decision)return;
  const {data,error}=await supabase.rpc("get_amora_speed_date_status");
  if(error)throw error;
  if(data?.state==="waiting"){
    amoraSpeedDateSession=null;
    join.hidden=true;leave.hidden=false;start.hidden=true;decision.hidden=true;
    status.textContent="Searching for a compatible member… You can leave the queue at any time.";
    scheduleAmoraSpeedDatePoll(user);
    return;
  }
  if(data?.state==="session"){
    if(amoraSpeedDateSession?.session_id!==data.session_id)amoraSpeedDateStartReadyAt=Date.now()+5000;
    amoraSpeedDateSession=data;
    join.hidden=true;leave.hidden=false;decision.hidden=data.status!=="awaiting_decision";
    amoraCallUserId=user.id;
    if(data.status==="active"){
      if(data.partner_id){
        const topic=`amora-speed-date:${data.session_id}`;
        if(amoraCallChannelTopic!==topic){
          await setupAmoraCallChannel(data.session_id,user,data.partner_id,"amora-speed-date");
        }
      }
      start.hidden=data.participant_a!==user.id;
      start.disabled=Date.now()<amoraSpeedDateStartReadyAt;
      if(data.participant_a!==user.id)status.textContent=`Connected with ${data.partner_name||"another member"}. Waiting for them to start the video date…`;
      else if(start.disabled||!amoraCallChannelReady)status.textContent="Preparing your private video room and giving your partner time to connect…";
      else status.textContent=`You're paired with ${data.partner_name||"another member"}. Start your 3-minute video date.`;
      startAmoraSpeedDateCountdown(data.ends_at);
      scheduleAmoraSpeedDatePoll(user);
      return;
    }
    start.hidden=true;
    if(data.status==="awaiting_decision"){
      if(amoraCallChannelTopic?.startsWith("amora-speed-date:")&&amoraCallChannel){
        try{await supabase.removeChannel(amoraCallChannel);}catch(error){console.warn("Speed date channel cleanup failed:",error);}
        amoraCallChannel=null;amoraCallChannelReady=false;amoraCallChannelTopic=null;amoraCallPartnerId=null;
      }
      decision.hidden=false;
      const alreadyLiked=data.liked_by_me===true;
      if(like){like.disabled=alreadyLiked;like.textContent=alreadyLiked?"✓ Liked":"♡ Like";}
      if(pass)pass.disabled=alreadyLiked;
      status.textContent=alreadyLiked
        ? (data.liked_by_them?"You both liked each other! Finishing your match…":"You liked them. Waiting for their decision…")
        : (data.liked_by_them?"They liked you! Choose Like to match or Pass.":"Your date ended. Choose Like or Pass.");
      scheduleAmoraSpeedDatePoll(user);
      return;
    }
  }
  if(data?.state==="unavailable"){
    stopAmoraSpeedDatePolling();
    stopAmoraSpeedDateCountdown();
    if(amoraCallChannelTopic?.startsWith("amora-speed-date:")&&amoraCallChannel){
      try{await supabase.removeChannel(amoraCallChannel);}catch(error){console.warn("Unavailable speed date channel cleanup failed:",error);}
      amoraCallChannel=null;amoraCallChannelReady=false;amoraCallChannelTopic=null;amoraCallPartnerId=null;
    }
    amoraSpeedDateSession=null;
    amoraSpeedDateStartReadyAt=0;
    join.hidden=true;leave.hidden=true;start.hidden=true;decision.hidden=true;
    if(like)like.disabled=true;
    if(pass)pass.disabled=true;
    status.textContent="Speed Dating is temporarily unavailable while Amora is under maintenance or Discover is switched off. Please check again later.";
    return;
  }
  stopAmoraSpeedDatePolling();
  stopAmoraSpeedDateCountdown();
  if(amoraCallChannelTopic?.startsWith("amora-speed-date:")&&amoraCallChannel){
    try{await supabase.removeChannel(amoraCallChannel);}catch(error){console.warn("Speed date channel cleanup failed:",error);}
    amoraCallChannel=null;amoraCallChannelReady=false;amoraCallChannelTopic=null;amoraCallPartnerId=null;
  }
  join.hidden=false;leave.hidden=true;start.hidden=true;decision.hidden=true;
  if(data?.state==="matched"){
    amoraSpeedDateSession=null;
    status.textContent="It's a match! You both liked each other. Open Messages to start chatting.";
    showToast("It's a match from Speed Dating!");
    await loadMatchedConversations(user);
  }else if(data?.state==="passed"){
    amoraSpeedDateSession=null;
    status.textContent="This speed date ended without a mutual Like. You can meet someone else.";
  }else if(data?.state==="expired"){
    amoraSpeedDateSession=null;
    status.textContent="The decision window expired. Join again when you're ready.";
  }else if(data?.state==="cancelled"){
    amoraSpeedDateSession=null;
    status.textContent="This speed date was ended. You can join the queue again.";
  }else{
    amoraSpeedDateSession=null;
    amoraSpeedDateStartReadyAt=0;
    status.textContent="Join the queue when you're ready to meet a compatible member.";
  }
  if(like){like.disabled=false;like.textContent="♡ Like";}
  if(pass)pass.disabled=false;
}
async function leaveAmoraSpeedDate(user){
  stopAmoraSpeedDatePolling();
  stopAmoraSpeedDateCountdown();
  if(amoraCallPeer)await endAmoraCall(true);
  const {error}=await supabase.rpc("leave_amora_speed_date");
  if(error)throw error;
  if(amoraCallChannelTopic?.startsWith("amora-speed-date:")&&amoraCallChannel){
    try{await supabase.removeChannel(amoraCallChannel);}catch(error){console.warn("Speed date channel cleanup failed:",error);}
    amoraCallChannel=null;amoraCallChannelReady=false;amoraCallChannelTopic=null;amoraCallPartnerId=null;
  }
  amoraSpeedDateSession=null;
  await refreshAmoraSpeedDateStatus(user);
}
document.getElementById("amoraSpeedDateJoin")?.addEventListener("click",async()=>{
  const {data:authData}=await supabase.auth.getUser();
  const user=authData?.user;
  if(!user){showToast("Sign in to join Speed Dating.");return;}
  const join=document.getElementById("amoraSpeedDateJoin");
  if(join)join.disabled=true;
  try{
    const {error}=await supabase.rpc("join_amora_speed_date_queue");
    if(error)throw error;
    await refreshAmoraSpeedDateStatus(user);
  }catch(error){
    showToast(error.message||"Could not join Speed Dating.");
  }finally{if(join)join.disabled=false;}
});
document.getElementById("amoraSpeedDateLeave")?.addEventListener("click",async()=>{
  const {data:authData}=await supabase.auth.getUser();
  if(!authData?.user)return;
  try{await leaveAmoraSpeedDate(authData.user);}catch(error){showToast(error.message||"Could not leave Speed Dating.");}
});
document.getElementById("amoraSpeedDateStartVideo")?.addEventListener("click",async()=>{
  if(!amoraSpeedDateSession)return;
  try{
    const {data:authData}=await supabase.auth.getUser();
    if(!authData?.user)throw new Error("Please sign in again.");
    amoraCallUserId=authData.user.id;
    await setupAmoraCallChannel(amoraSpeedDateSession.session_id,authData.user,amoraSpeedDateSession.partner_id,"amora-speed-date");
    await startAmoraCall("video",{channelId:amoraSpeedDateSession.session_id,partnerId:amoraSpeedDateSession.partner_id,topicPrefix:"amora-speed-date"});
  }catch(error){showToast(error.message||"Could not start your video date.");}
});
async function respondToAmoraSpeedDate(likeChoice){
  if(!amoraSpeedDateSession)return;
  const like=document.getElementById("amoraSpeedDateLike");
  const pass=document.getElementById("amoraSpeedDatePass");
  if(like)like.disabled=true;if(pass)pass.disabled=true;
  try{
    const {error}=await supabase.rpc("respond_amora_speed_date",{p_session_id:amoraSpeedDateSession.session_id,p_like:likeChoice});
    if(error)throw error;
    const {data:authData}=await supabase.auth.getUser();
    await refreshAmoraSpeedDateStatus(authData?.user||null);
  }catch(error){
    showToast(error.message||"Your response could not be saved.");
    if(like)like.disabled=false;if(pass)pass.disabled=false;
  }
}
document.getElementById("amoraSpeedDateLike")?.addEventListener("click",()=>respondToAmoraSpeedDate(true));
document.getElementById("amoraSpeedDatePass")?.addEventListener("click",()=>respondToAmoraSpeedDate(false));

// AMORA PRIVATE MESSAGING
let activeConversationId = null;
let messageChannel = null;
let typingChannel = null;
let typingTimeout = null;
let activeChatUserId = null;

function stopTypingIndicator() {
  if (typingTimeout) {
    clearTimeout(typingTimeout);
    typingTimeout = null;
  }

  const indicator = document.getElementById("typingIndicator");

  if (indicator) {
    indicator.hidden = true;
  }
}

async function setupTypingIndicator(conversationId, user) {
  if (typingChannel) {
    await supabase.removeChannel(typingChannel);
    typingChannel = null;
  }

  stopTypingIndicator();
  activeChatUserId = user.id;

  typingChannel = supabase
    .channel(`typing:${conversationId}`, { config: { private: true } })
    .on("broadcast", { event: "typing" }, ({ payload }) => {
      if (payload.userId === activeChatUserId) return;

      const indicator = document.getElementById("typingIndicator");

      if (indicator) {
        indicator.hidden = !payload.isTyping;
      }

      if (typingTimeout) clearTimeout(typingTimeout);

      typingTimeout = setTimeout(() => {
        if (indicator) indicator.hidden = true;
      }, 2500);
    })
    .subscribe();
}

async function sendTypingStatus(isTyping) {
  if (!typingChannel || !activeChatUserId) return;

  await typingChannel.send({
    type: "broadcast",
    event: "typing",
    payload: {
      userId: activeChatUserId,
      isTyping: isTyping
    }
  });
}

// LIVE PRIVATE MESSAGE UPDATES WITH AUTOMATIC RECOVERY
let messageReconnectTimer = null;
let messageReconnectAttempts = 0;
async function setupMessageUpdates(conversationId) {
  if (messageReconnectTimer) {
    clearTimeout(messageReconnectTimer);
    messageReconnectTimer = null;
  }
  if (messageChannel) {
    const previousChannel = messageChannel;
    messageChannel = null;
    await supabase.removeChannel(previousChannel);
  }

  const channel = supabase
    .channel(`messages:${conversationId}`, { config: { private: true } })
    .on(
      "postgres_changes",
      {
        event: "INSERT",
        schema: "public",
        table: "messages",
        filter: `conversation_id=eq.${conversationId}`
      },
      async payload => {
        if (activeConversationId !== conversationId) return;
        if (payload.new.sender_id === activeChatUserId) return;
        await loadConversationMessages(conversationId, { id: activeChatUserId });
      }
    )
    .on(
      "postgres_changes",
      {
        event: "UPDATE",
        schema: "public",
        table: "messages",
        filter: `conversation_id=eq.${conversationId}`
      },
      async () => {
        if (activeConversationId !== conversationId) return;
        await loadConversationMessages(conversationId, { id: activeChatUserId });
      }
    );

  messageChannel = channel;
  channel.subscribe(status => {
    if (messageChannel !== channel || activeConversationId !== conversationId) return;
    if (status === "SUBSCRIBED") {
      messageReconnectAttempts = 0;
      return;
    }
    if (["CHANNEL_ERROR", "TIMED_OUT", "CLOSED"].includes(status)) {
      if (messageReconnectTimer) clearTimeout(messageReconnectTimer);
      const delay = Math.min(15000, 1000 * (2 ** Math.min(messageReconnectAttempts, 4)));
      messageReconnectAttempts += 1;
      showToast("Live messages paused. Reconnecting…");
      messageReconnectTimer = setTimeout(async () => {
        if (activeConversationId !== conversationId || messageChannel !== channel) return;
        messageChannel = null;
        await supabase.removeChannel(channel).catch(() => {});
        try {
          await setupMessageUpdates(conversationId);
          if (activeConversationId === conversationId) {
            await loadConversationMessages(conversationId, { id: activeChatUserId });
          }
        } catch (error) {
          console.warn("Message channel recovery failed:", error);
        }
      }, delay);
    }
  });
}

async function loadConversationMessages(conversationId, user) {
  const messagesBox = document.getElementById("chatMessages");

  if (!messagesBox) return;

  messagesBox.replaceChildren();

  const { data: messages, error } = await supabase
    .from("messages")
    .select("id, sender_id, body, created_at, message_type, media_path, duration_seconds, read_at")
    .eq("conversation_id", conversationId)
    .order("created_at", { ascending: true });

  if (error) {
    showToast("Could not load messages.");
    console.error("Messages error:", error);
    return;
  }

  if (!messages || messages.length === 0) {
    messagesBox.textContent = "No messages yet. Say hello!";
    return;
  }

  const messageIds = messages.map(message => message.id);
  const { data: reactions, error: reactionsError } = await supabase
    .from("message_reactions")
    .select("message_id, user_id, emoji")
    .in("message_id", messageIds);
  if (reactionsError) console.warn("Message reactions unavailable:", reactionsError.message);
  const reactionMap = new Map();
  for (const reaction of reactions || []) {
    if (!reactionMap.has(reaction.message_id)) reactionMap.set(reaction.message_id, []);
    reactionMap.get(reaction.message_id).push(reaction);
  }

  for (const message of messages) {
    const item = document.createElement("article");
    item.className = message.sender_id === user.id
      ? "chat-message sent"
      : "chat-message received";

    if (message.message_type === "sticker") {
      const sticker = document.createElement("div");
      sticker.className = "chat-sticker-message";
      sticker.textContent = message.body;
      sticker.setAttribute("aria-label", "Sticker");
      item.append(sticker);
    } else if (message.message_type === "image" || message.message_type === "video" || message.message_type === "voice") {
      const { data: signed, error: signedError } = await supabase.storage
        .from("chat-media")
        .createSignedUrl(message.media_path, 3600);
      if (signedError) {
        const unavailable = document.createElement("p");
        unavailable.textContent = "Attachment unavailable";
        item.append(unavailable);
      } else if (message.message_type === "image") {
        const image = document.createElement("img");
        image.className = "chat-attachment-image";
        image.src = signed.signedUrl;
        image.alt = "Shared photo";
        image.loading = "lazy";
        image.addEventListener("click", () => window.open(signed.signedUrl, "_blank", "noopener"));
        item.append(image);
      } else if (message.message_type === "video") {
        const video = document.createElement("video");
        video.className = "chat-attachment-video";
        video.src = signed.signedUrl;
        video.controls = true;
        video.playsInline = true;
        item.append(video);
      } else {
        const audio = document.createElement("audio");
        audio.className = "chat-voice-player";
        audio.src = signed.signedUrl;
        audio.controls = true;
        audio.preload = "metadata";
        item.append(audio);
        const voiceLabel = document.createElement("p");
        voiceLabel.textContent = "Voice message";
        item.append(voiceLabel);
      }
    } else {
      const body = document.createElement("p");
      body.textContent = message.body;
      item.append(body);
    }

    const messageReactions = reactionMap.get(message.id) || [];
    const reactionBar = document.createElement("div");
    reactionBar.className = "chat-reaction-bar";
    for (const emoji of ["❤️", "😂", "👍", "😍"]) {
      const matching = messageReactions.filter(reaction => reaction.emoji === emoji);
      const reactionButton = document.createElement("button");
      reactionButton.type = "button";
      reactionButton.className = "chat-reaction-button";
      reactionButton.textContent = matching.length ? `${emoji} ${matching.length}` : emoji;
      reactionButton.setAttribute("aria-label", `React with ${emoji}`);
      if (matching.some(reaction => reaction.user_id === user.id)) reactionButton.classList.add("selected");
      reactionButton.addEventListener("click", async () => {
        reactionButton.disabled = true;
        try {
          const mine = matching.some(reaction => reaction.user_id === user.id);
          const result = mine
            ? await supabase.from("message_reactions").delete().eq("message_id", message.id).eq("user_id", user.id).eq("emoji", emoji)
            : await supabase.from("message_reactions").insert({message_id:message.id,user_id:user.id,emoji});
          if (result.error) throw result.error;
          await loadConversationMessages(conversationId, user);
        } catch (error) {
          showToast(error.message || "Could not update reaction.");
          reactionButton.disabled = false;
        }
      });
      reactionBar.append(reactionButton);
    }
    item.append(reactionBar);

    const date = document.createElement("small");
    const messageDate = new Date(message.created_at);
    date.textContent = messageDate.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
    if (message.sender_id === user.id && message.read_at) date.textContent += " · Seen";
    item.append(date);
    messagesBox.append(item);
  }

  messagesBox.scrollTop = messagesBox.scrollHeight;
  const { error: readError } = await supabase.rpc("mark_amora_conversation_read", {
    p_conversation_id: conversationId
  });
  if (readError) console.warn("Could not update chat read status:", readError.message);
}

async function openConversation(conversationId, memberName, user, avatarUrl = "", partnerId = null) {
  if(activeConversationId&&activeConversationId!==conversationId){
    await endAmoraCall(true);
    if(amoraCallChannel){await supabase.removeChannel(amoraCallChannel);amoraCallChannel=null;amoraCallChannelReady=false;}
  }
  activeConversationId=conversationId;activeChatPartnerId=partnerId;amoraCallUserId=user.id;
  ensureAmoraCallUi();
  await setupAmoraCallChannel(conversationId,user).catch(error=>console.warn("Call channel not ready yet:",error.message));
  await setupTypingIndicator(conversationId,user);
  await setupMessageUpdates(conversationId);

  const chatWindow = document.getElementById("chatWindow");
  const chatMemberName = document.getElementById("chatMemberName");
  const chatMemberAvatar = document.getElementById("chatMemberAvatar");
  const chatApp = document.getElementById("amoraChatApp");

  if (chatMemberName) chatMemberName.textContent = memberName;
  const chatMemberStatus = document.getElementById("chatMemberStatus");
  if (chatMemberStatus) chatMemberStatus.textContent = "Amora member";
  if (chatMemberAvatar) {
    chatMemberAvatar.replaceChildren();
    if (avatarUrl) {
      const photo = document.createElement("img");
      photo.src = avatarUrl;
      photo.alt = "";
      chatMemberAvatar.append(photo);
    } else {
      chatMemberAvatar.textContent = (memberName.trim()[0] || "♡").toUpperCase();
    }
  }

  if (chatWindow) chatWindow.hidden = false;
  renderAmoraConversationStarters();
  chatApp?.classList.add("chat-open");
  document.getElementById("messages")?.classList.add("chat-view-active");
  await loadConversationMessages(conversationId, user);
  // Keep the chat keyboard closed until the member taps the composer.
}

async function loadLikedMemberHighlights(user) {
  const strip = document.getElementById("likedMembersHighlights");
  if (!strip) return;
  strip.replaceChildren();
  strip.hidden = true;
  if (!user) return;

  try {
    const { data: likes, error: likesError } = await supabase
      .from("profile_likes")
      .select("to_user_id")
      .eq("from_user_id", user.id)
      .order("created_at", { ascending: false })
      .limit(30);
    if (likesError) throw likesError;

    const likedIds = [...new Set((likes || []).map(item => item.to_user_id).filter(Boolean))];
    if (!likedIds.length) return;

    const { data: profiles, error: profilesError } = await supabase
      .from("profiles")
      .select("id, username, display_name, avatar_url")
      .in("id", likedIds);
    if (profilesError) throw profilesError;

    const { data: moments, error: momentsError } = await supabase
      .from("moments")
      .select("id, user_id, media_path, media_type, caption, created_at")
      .in("user_id", likedIds)
      .order("created_at", { ascending: false })
      .limit(60);
    if (momentsError) throw momentsError;

    const profileMap = new Map((profiles || []).map(profile => [profile.id, profile]));
    const latestMomentByUser = new Map();
    for (const moment of moments || []) {
      if (!latestMomentByUser.has(moment.user_id)) latestMomentByUser.set(moment.user_id, moment);
    }

    strip.replaceChildren();
    const heading = document.createElement("div");
    heading.className = "liked-highlights-heading";
    heading.textContent = "People you liked";
    const rail = document.createElement("div");
    rail.className = "liked-highlights-rail";

    for (const userId of likedIds) {
      const profile = profileMap.get(userId);
      if (!profile) continue;
      const memberName = profile.display_name || profile.username || "Amora member";
      const card = document.createElement("div");
      card.className = "liked-highlight-card";

      const avatarWrap = document.createElement("div");
      avatarWrap.className = "liked-highlight-avatar";
      if (profile.avatar_url) {
        const avatar = document.createElement("img");
        avatar.src = profile.avatar_url;
        avatar.alt = memberName;
        avatar.loading = "lazy";
        avatarWrap.append(avatar);
      } else {
        avatarWrap.textContent = (memberName.trim()[0] || "♡").toUpperCase();
      }

      const onlineDot = document.createElement("span");
      onlineDot.className = "liked-highlight-online";
      onlineDot.setAttribute("aria-label", "Online");
      onlineDot.hidden = !onlineUserIds.has(userId);
      avatarWrap.append(onlineDot);

      const moment = latestMomentByUser.get(userId);
      if (moment) {
        avatarWrap.classList.add("has-new-post");
        const postDot = document.createElement("span");
        postDot.className = "liked-highlight-new-post";
        postDot.title = moment.caption || "New post";
        postDot.textContent = moment.media_type === "video" ? "▶" : "✦";
        avatarWrap.append(postDot);
      }

      const name = document.createElement("strong");
      name.textContent = memberName;
      name.title = memberName;
      card.append(avatarWrap, name);
      rail.append(card);
    }

    if (rail.children.length) {
      strip.append(heading, rail);
      strip.hidden = false;
    }
  } catch (error) {
    console.error("Liked member highlights error:", error);
    strip.hidden = true;
  }
}

async function loadMatchedConversations(user) {
  const list = document.getElementById("conversationsList");
  const chatWindow = document.getElementById("chatWindow");
if (!list || !user || !supabase) return;

  await loadLikedMemberHighlights(user);
  list.replaceChildren();

  if (chatWindow) chatWindow.hidden = true;

  activeConversationId = null;

  try {
    const { data: matches, error: matchesError } = await supabase
      .from("matches")
      .select("id, user_a, user_b")
      .or(`user_a.eq.${user.id},user_b.eq.${user.id}`);

    if (matchesError) throw matchesError;

    const visibleMatches = [];

    for (const match of matches || []) {
      const otherUserId =
        match.user_a === user.id ? match.user_b : match.user_a;

      const { data: isBlocked, error: blockError } =
        await supabase.rpc("are_users_blocked", {
          user_one: user.id,
          user_two: otherUserId
        });

      if (blockError) throw blockError;

      if (!isBlocked) visibleMatches.push(match);
    }

    if (visibleMatches.length === 0) {
      list.textContent =
        "You don't have any available conversations yet.";

return;
    }

const matchIds = visibleMatches.map(match => match.id);

    const { data: existingConversations, error: conversationsError } =
      await supabase
        .from("conversations")
        .select("id, match_id")
        .in("match_id", matchIds);

    if (conversationsError) throw conversationsError;

    const conversationMap = new Map(
      (existingConversations || []).map(item => [
        item.match_id,
        item.id
      ])
    );

    for (const match of visibleMatches) {
      if (conversationMap.has(match.id)) continue;

      const { data: created, error: createError } = await supabase
        .from("conversations")
        .insert({ match_id: match.id })
        .select("id, match_id")
        .single();

      if (createError) {
        const { data: existing } = await supabase
          .from("conversations")
          .select("id, match_id")
          .eq("match_id", match.id)
          .maybeSingle();

        if (!existing) throw createError;

        conversationMap.set(existing.match_id, existing.id);
      } else {
        conversationMap.set(created.match_id, created.id);
      }
    }

    const otherUserIds = visibleMatches.map(match =>
      match.user_a === user.id ? match.user_b : match.user_a
    );

    const { data: profiles, error: profilesError } = await supabase
      .from("profiles")
      .select("id, display_name, username, avatar_url")
      .in("id", otherUserIds);

    if (profilesError) throw profilesError;

    const profileMap = new Map(
      (profiles || []).map(profile => [profile.id, profile])
    );

    for (const match of visibleMatches) {
      const otherUserId =
        match.user_a === user.id ? match.user_b : match.user_a;

      const profile = profileMap.get(otherUserId);
      const conversationId = conversationMap.get(match.id);

      if (!conversationId) continue;

      const memberName =
        profile?.display_name ||
        profile?.username ||
        "Amora member";

      const entry = document.createElement("div");
      entry.className = "amora-conversation-entry";
      const button = document.createElement("button");
      button.type = "button";
      button.className = "conversation-button";
      button.dataset.memberName = memberName.toLowerCase();

      const avatar = document.createElement("span");
      avatar.className = "conversation-avatar";
      if (profile?.avatar_url) {
        const photo = document.createElement("img");
        photo.src = profile.avatar_url;
        photo.alt = "";
        photo.loading = "lazy";
        avatar.append(photo);
      } else {
        avatar.textContent = (memberName.trim()[0] || "♡").toUpperCase();
      }

      const details = document.createElement("span");
      details.className = "conversation-details";
      const name = document.createElement("strong");
      name.textContent = memberName;
      const preview = document.createElement("small");
      preview.textContent = "Start a conversation";
      const meta = document.createElement("span");
      meta.className = "conversation-meta";
      meta.textContent = "";
      details.append(name, preview);

      const { data: latestMessage } = await supabase
        .from("messages")
        .select("body, created_at")
        .eq("conversation_id", conversationId)
        .order("created_at", { ascending: false })
        .limit(1)
        .maybeSingle();

      if (latestMessage) {
        preview.textContent = latestMessage.body || "Photo or attachment";
        meta.textContent = new Date(latestMessage.created_at).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
      }

      const presence = document.createElement("span");
      presence.className = "conversation-presence";
      presence.setAttribute("aria-label", "Amora member");
      button.append(avatar, details, meta, presence);
      button.addEventListener("click", () => {
        document.querySelectorAll("#conversationsList .conversation-button").forEach(item => item.classList.remove("active"));
        button.classList.add("active");
        openConversation(conversationId, memberName, user, profile?.avatar_url || "", otherUserId);
      });

      const unmatchButton = document.createElement("button");
      unmatchButton.type = "button";
      unmatchButton.className = "btn secondary amora-unmatch-button";
      unmatchButton.textContent = "Unmatch";
      unmatchButton.setAttribute("aria-label", "Unmatch " + memberName);
      unmatchButton.addEventListener("click", async event => {
        event.stopPropagation();
        if (!confirm("Unmatch " + memberName + "? This permanently removes the match, conversation and its messages for both members.")) return;
        unmatchButton.disabled = true;
        try {
          const { data, error } = await supabase.rpc("unmatch_amora_member", { p_match_id: match.id });
          if (error) throw error;
          if (!data) throw new Error("This match is no longer available.");
          if (activeConversationId === conversationId) {
            await endAmoraCall(true).catch(() => {});
            if (amoraCallChannel) { await supabase.removeChannel(amoraCallChannel); amoraCallChannel = null; amoraCallChannelReady = false; }
            activeConversationId = null;
            activeChatPartnerId = null;
            document.getElementById("chatWindow").hidden = true;
            document.getElementById("amoraChatApp")?.classList.remove("chat-open");
            document.getElementById("messages")?.classList.remove("chat-view-active");
          }
          showToast("Match and conversation removed.");
          await loadMatchedConversations(user);
        } catch (error) {
          showToast(error.message || "Could not unmatch this member.");
          unmatchButton.disabled = false;
        }
      });
      entry.append(button, unmatchButton);
      list.append(entry);
    }

    if (!list.children.length) {
      list.textContent = "Your matches could not be displayed.";
    }

  } catch (error) {
    console.error("Conversations error:", error);
    list.textContent = "Could not load your conversations.";
  }
  }
// CHAT LIST SEARCH AND MOBILE BACK NAVIGATION
const conversationSearch = document.getElementById("conversationSearch");
const messageSearchHeader = document.getElementById("messageSearchHeader");
function filterAmoraConversations(value) {
  const query = value.trim().toLowerCase();
  document.querySelectorAll("#conversationsList .conversation-button").forEach(button => {
    const searchable = (button.dataset.memberName + " " + button.textContent).toLowerCase();
    const hidden = !searchable.includes(query);
    button.hidden = hidden;
    const entry = button.closest(".amora-conversation-entry");
    if (entry) entry.hidden = hidden;
  });
}
conversationSearch?.addEventListener("input", () => filterAmoraConversations(conversationSearch.value));
messageSearchHeader?.addEventListener("input", () => {
  if (conversationSearch) conversationSearch.value = messageSearchHeader.value;
  filterAmoraConversations(messageSearchHeader.value);
});

document.getElementById("backToConversations")?.addEventListener("click", async () => {
  await endAmoraCall(false);
  if (amoraCallChannel) { await supabase.removeChannel(amoraCallChannel); amoraCallChannel = null; amoraCallChannelReady = false; }
  activeChatPartnerId = null;
  document.getElementById("amoraChatApp")?.classList.remove("chat-open");
  document.getElementById("messages")?.classList.remove("chat-view-active");
  const chatWindow = document.getElementById("chatWindow");
  if (chatWindow) chatWindow.hidden = true;
  activeConversationId = null;
  stopTypingIndicator();
});

// MESSAGE CHARACTER COUNTER
const messageInput = document.getElementById("messageInput");
const messageCharacterCount =
  document.getElementById("messageCharacterCount");

messageInput?.addEventListener("input", () => {
  if (messageCharacterCount) {
    messageCharacterCount.textContent =
      `${messageInput.value.length} / 5000`;
  }
});
// SEND TYPING STATUS
let typingSendTimeout = null;

messageInput?.addEventListener("input", async () => {
  if (!activeConversationId) return;

  await sendTypingStatus(true);

  if (typingSendTimeout) {
    clearTimeout(typingSendTimeout);
  }

  typingSendTimeout = setTimeout(() => {
    sendTypingStatus(false);
  }, 1200);
});
// SEND PRIVATE MESSAGE
// Local, privacy-first message screening. Message text is not sent to an AI service.
function getAmoraMessageSafetyWarnings(message) {
  const warnings = [];
  const text = String(message || "");
  if (/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i.test(text) ||
      /(?:\+?\d[\d .()\-]{7,}\d)/.test(text)) {
    warnings.push("This may contain an email address or phone number. Share contact details only when you trust the person.");
  }
  if (/\b(?:otp|one[- ]time code|verification code|login code|password|pin|mpesa pin|m-pesa pin|bank details)\b/i.test(text)) {
    warnings.push("Never share passwords, PINs, OTPs or banking credentials with another member.");
  }
  if (/\b(?:send|transfer|pay|deposit|loan|borrow)\b.{0,60}\b(?:money|cash|mpesa|m-pesa|crypto|bitcoin|gift card|fee)\b/i.test(text) ||
      /\b(?:money|cash|mpesa|m-pesa|crypto|bitcoin|gift card|fee)\b.{0,60}\b(?:send|transfer|pay|deposit|loan|borrow)\b/i.test(text)) {
    warnings.push("Be cautious with requests involving money, transfers, gift cards or cryptocurrency. Never send money to someone you have not independently verified.");
  }
  if (/\b(?:threaten|hurt you|blackmail|expose your|share your photos|send nudes|you owe me)\b/i.test(text)) {
    warnings.push("This may involve coercion, threats or intimate-image pressure. Keep a record and use Amora's block and report tools if needed.");
  }
  return warnings;
}

const sendMessageForm = document.getElementById("sendMessageForm");

sendMessageForm?.addEventListener("submit", async event => {
  event.preventDefault();

  if (!authReady || !activeConversationId) {
    showToast("Open a conversation before sending a message.");
    return;
  }

  const messageInput = document.getElementById("messageInput");
  const message = messageInput?.value.trim();

  if (!message) return;

  const safetyWarnings = getAmoraMessageSafetyWarnings(message);
  if (safetyWarnings.length) {
    const proceed = window.confirm(
      "Amora Safety Check\n\n" +
      safetyWarnings.map(item => "• " + item).join("\n") +
      "\n\nReview your message before sending. Only continue if you are comfortable sharing it."
    );
    if (!proceed) {
      messageInput.focus();
      return;
    }
  }

  const sendButton = sendMessageForm.querySelector(
    'button[type="submit"]'
  );

  if (sendButton) sendButton.disabled = true;

  try {
    const { data: { user }, error: userError } =
      await supabase.auth.getUser();

    if (userError) throw userError;
    if (!user) throw new Error("Please log in again.");

    const { error } = await supabase
      .from("messages")
      .insert({
        conversation_id: activeConversationId,
        sender_id: user.id,
        body: message
      });

    if (error) throw error;

    messageInput.value = "";
    if (typingSendTimeout) {
  clearTimeout(typingSendTimeout);
  typingSendTimeout = null;
}

await sendTypingStatus(false);
stopTypingIndicator();
    if (messageCharacterCount) {
  messageCharacterCount.textContent = "0 / 5000";
}

    await loadConversationMessages(activeConversationId, user);

  } catch (error) {
    console.error("Send message error:", error);
    showToast(error.message || "Could not send your message.");
  } finally {
    if (sendButton) sendButton.disabled = false;
  }
});
// OPTIONAL MESSAGE READ RECEIPTS
const readReceiptToggle = document.getElementById("shareReadReceipts");
async function loadReadReceiptPreference(user) {
  if (!readReceiptToggle) return;
  readReceiptToggle.disabled = !user;
  if (!user) {
    readReceiptToggle.checked = false;
    return;
  }
  const { data, error } = await supabase
    .from("member_message_preferences")
    .select("share_read_receipts")
    .eq("user_id", user.id)
    .maybeSingle();
  if (error) {
    console.warn("Read receipt preference unavailable:", error.message);
    readReceiptToggle.checked = true;
    return;
  }
  readReceiptToggle.checked = data?.share_read_receipts ?? true;
}
readReceiptToggle?.addEventListener("change", async () => {
  if (!authReady) return;
  const { data: { user }, error: userError } = await supabase.auth.getUser();
  if (userError || !user) {
    readReceiptToggle.checked = false;
    showToast("Please sign in to change this setting.");
    return;
  }
  readReceiptToggle.disabled = true;
  const { error } = await supabase.from("member_message_preferences").upsert({
    user_id: user.id,
    share_read_receipts: readReceiptToggle.checked,
    updated_at: new Date().toISOString()
  }, { onConflict: "user_id" });
  readReceiptToggle.disabled = false;
  if (error) {
    readReceiptToggle.checked = !readReceiptToggle.checked;
    showToast("Could not save read receipt preference.");
    console.error("Read receipt preference error:", error);
  } else {
    showToast(readReceiptToggle.checked ? "Read receipts are on." : "Read receipts are off.");
  }
});

// PRIVATE CHAT MEDIA AND VOICE MESSAGES
async function uploadChatMedia(file, messageType, durationSeconds = null, conversationIdOverride = null) {
  const conversationId = conversationIdOverride || activeConversationId;
  if (!authReady || !conversationId || !file) return;
  const { data: { user }, error: userError } = await supabase.auth.getUser();
  if (userError) throw userError;
  if (!user) throw new Error("Please log in again.");

  const safeExtension = (file.name.split(".").pop() || (messageType === "voice" ? "webm" : "bin")).toLowerCase().replace(/[^a-z0-9]/g, "");
  const path = `${conversationId}/${user.id}/${crypto.randomUUID()}.${safeExtension}`;
  const { error: uploadError } = await supabase.storage.from("chat-media").upload(path, file, {
    cacheControl: "3600",
    contentType: file.type || "application/octet-stream",
    upsert: false
  });
  if (uploadError) throw uploadError;

  const label = messageType === "image" ? "Photo" : messageType === "video" ? "Video" : "Voice message";
  const { error: insertError } = await supabase.from("messages").insert({
    conversation_id: conversationId,
    sender_id: user.id,
    body: label,
    message_type: messageType,
    media_path: path,
    media_mime_type: file.type || null,
    duration_seconds: durationSeconds
  });
  if (insertError) {
    await supabase.storage.from("chat-media").remove([path]);
    throw insertError;
  }
  if (activeConversationId === conversationId) await loadConversationMessages(conversationId, user);
}

const chatMediaInput = document.getElementById("chatMediaInput");
const attachChatMediaButton = document.getElementById("attachChatMediaButton");
attachChatMediaButton?.addEventListener("click", () => {
  if (!activeConversationId) { showToast("Open a conversation first."); return; }
  if (chatMediaInput) {
    chatMediaInput.accept = "image/*,video/*";
    chatMediaInput.click();
  }
});
chatMediaInput?.addEventListener("change", async () => {
  const file = chatMediaInput.files?.[0];
  const conversationId = activeConversationId;
  chatMediaInput.value = "";
  if (!file) return;
  const imageTypes = ["image/jpeg","image/png","image/webp","image/gif"];
  const videoTypes = ["video/mp4","video/webm","video/quicktime"];
  const kind = imageTypes.includes(file.type) ? "image" : videoTypes.includes(file.type) ? "video" : "";
  if (!kind) { showToast("Use a JPG, PNG, WEBP, GIF, MP4, WEBM or MOV file."); return; }
  const limit = 20 * 1024 * 1024;
  if (file.size > limit) { showToast("Photos and videos must be 20 MB or smaller."); return; }
  try {
    attachChatMediaButton.disabled = true;
    await uploadChatMedia(file, kind, null, conversationId);
    showToast(kind === "image" ? "Photo sent." : "Video sent.");
  } catch (error) {
    console.error("Chat attachment error:", error);
    showToast(error.message || "Could not send attachment.");
  } finally {
    attachChatMediaButton.disabled = false;
  }
});

// STICKER PICKER AND GIF FILE SHORTCUT
const stickerPicker = document.getElementById("chatStickerPicker");
const stickerPickerButton = document.getElementById("chatStickerButton");
const gifPickerButton = document.getElementById("chatGifButton");
stickerPickerButton?.addEventListener("click", () => {
  if (!activeConversationId) { showToast("Open a conversation first."); return; }
  if (stickerPicker) stickerPicker.hidden = !stickerPicker.hidden;
});
stickerPicker?.addEventListener("click", async event => {
  const button = event.target.closest("[data-amora-sticker]");
  if (!button || !activeConversationId) return;
  const sticker = button.dataset.amoraSticker;
  button.disabled = true;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please sign in again.");
    const { error } = await supabase.from("messages").insert({
      conversation_id: activeConversationId,
      sender_id: user.id,
      body: sticker,
      message_type: "sticker"
    });
    if (error) throw error;
    stickerPicker.hidden = true;
    await loadConversationMessages(activeConversationId, user);
  } catch (error) {
    showToast(error.message || "Could not send sticker.");
  } finally {
    button.disabled = false;
  }
});
gifPickerButton?.addEventListener("click", () => {
  if (!activeConversationId) { showToast("Open a conversation first."); return; }
  if (chatMediaInput) chatMediaInput.accept = "image/gif";
  chatMediaInput?.click();
});


let amoraVoiceRecorder = null;
let amoraVoiceChunks = [];
let amoraVoiceStartedAt = 0;
let amoraVoiceStopTimer = null;
const voiceMessageButton = document.getElementById("voiceMessageButton");
voiceMessageButton?.addEventListener("click", async () => {
  if (amoraVoiceRecorder?.state === "recording") {
    amoraVoiceRecorder.stop();
    voiceMessageButton.disabled = true;
    voiceMessageButton.textContent = "…";
    return;
  }
  if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder === "undefined") {
    showToast("Voice recording is not supported by this browser.");
    return;
  }
  try {
    const voiceConversationId = activeConversationId;
    if (!voiceConversationId) { showToast("Open a conversation first."); return; }
    const stream = await navigator.mediaDevices.getUserMedia({audio:true});
    const mimeType = ["audio/webm;codecs=opus","audio/webm","audio/mp4"].find(type => MediaRecorder.isTypeSupported(type));
    amoraVoiceRecorder = new MediaRecorder(stream, mimeType ? {mimeType} : undefined);
    amoraVoiceChunks = [];
    amoraVoiceStartedAt = Date.now();
    amoraVoiceRecorder.addEventListener("dataavailable", event => {
      if (event.data.size) amoraVoiceChunks.push(event.data);
    });
    amoraVoiceRecorder.addEventListener("stop", async () => {
      clearTimeout(amoraVoiceStopTimer);
      stream.getTracks().forEach(track => track.stop());
      const seconds = Math.max(1, Math.round((Date.now() - amoraVoiceStartedAt) / 1000));
      const blob = new Blob(amoraVoiceChunks, {type: amoraVoiceRecorder.mimeType || "audio/webm"});
      try {
        if (blob.size > 10 * 1024 * 1024) throw new Error("Voice messages must be 10 MB or smaller.");
        const extension = blob.type.includes("mp4") ? "m4a" : "webm";
        const voiceFile = new File([blob], `voice-message.${extension}`, {type:blob.type});
        await uploadChatMedia(voiceFile, "voice", seconds, voiceConversationId);
        showToast("Voice message sent.");
      } catch (error) {
        showToast(error.message || "Could not send voice message.");
      } finally {
        voiceMessageButton.disabled = false;
        voiceMessageButton.textContent = "🎙";
        amoraVoiceRecorder = null;
      }
    }, {once:true});
    amoraVoiceRecorder.start();
    voiceMessageButton.textContent = "■";
    voiceMessageButton.title = "Stop recording";
    amoraVoiceStopTimer = setTimeout(() => {
      if (amoraVoiceRecorder?.state === "recording") amoraVoiceRecorder.stop();
    }, 120000);
    showToast("Recording… tap the button again to send.");
  } catch (error) {
    showToast(error.message || "Microphone permission is needed to record voice messages.");
  }
});

// REFRESH PRIVATE MESSAGES
const refreshMessagesButton =
  document.getElementById("refreshMessagesButton");

refreshMessagesButton?.addEventListener("click", async () => {
  if (!authReady || !activeConversationId) {
    showToast("Open a conversation first.");
    return;
  }

  try {
    const { data: { user }, error } =
      await supabase.auth.getUser();

    if (error) throw error;
    if (!user) throw new Error("Please log in again.");

    await loadConversationMessages(activeConversationId, user);
    showToast("Messages refreshed.");
  } catch (error) {
    console.error("Refresh messages error:", error);
    showToast(error.message || "Could not refresh messages.");
  }
});
// AMORA NOTIFICATIONS — unread counts, safe actions and live refresh.
let amoraNotificationChannel = null;
let amoraNotificationUserId = null;
let amoraNotificationReconnectTimer = null, amoraNotificationReconnectAttempts = 0;
async function setupAmoraNotificationChannel(user) {
  if(amoraNotificationUserId===user.id&&amoraNotificationChannel)return;
  if(amoraNotificationReconnectTimer){clearTimeout(amoraNotificationReconnectTimer);amoraNotificationReconnectTimer=null;}
  if(amoraNotificationChannel){const old=amoraNotificationChannel;amoraNotificationChannel=null;try{await supabase.removeChannel(old);}catch(error){console.warn("Notification channel cleanup failed:",error);}}
  amoraNotificationUserId=user.id;
  const channel=supabase.channel("amora-notifications-"+user.id)
    .on("postgres_changes",{event:"*",schema:"public",table:"notifications",filter:"user_id=eq."+user.id},()=>{
      if(document.getElementById("notifications")?.classList.contains("active"))loadNotifications(user);
      else refreshAmoraUnreadCount(user);
    });
  amoraNotificationChannel=channel;
  channel.subscribe(status=>{
    if(amoraNotificationChannel!==channel)return;
    if(status==="SUBSCRIBED"){
      amoraNotificationReconnectAttempts=0;
      if(amoraNotificationReconnectTimer){clearTimeout(amoraNotificationReconnectTimer);amoraNotificationReconnectTimer=null;}
    } else if(["CHANNEL_ERROR","TIMED_OUT","CLOSED"].includes(status)){
      amoraNotificationChannel=null;
      const delay=Math.min(20000,1000*(2**Math.min(amoraNotificationReconnectAttempts,4)));
      amoraNotificationReconnectAttempts+=1;
      if(amoraNotificationReconnectTimer)clearTimeout(amoraNotificationReconnectTimer);
      amoraNotificationReconnectTimer=setTimeout(()=>{
        amoraNotificationReconnectTimer=null;
        if(amoraNotificationUserId===user.id&&!amoraNotificationChannel)setupAmoraNotificationChannel(user).catch(error=>console.warn("Notification reconnect failed:",error));
      },delay);
    }
  });
}
async function refreshAmoraUnreadCount(user) {
  const countLabel = document.getElementById("amoraNotificationCount");
  const bell = document.querySelector(".notification-icon");
  if (!user || !supabase) return;
  const { count, error } = await supabase.from("notifications")
    .select("id", { count: "exact", head: true })
    .eq("user_id", user.id).is("read_at", null);
  if (error) {
    console.warn("Unread notification count unavailable:", error.message);
    if (countLabel) countLabel.textContent = "Notification count unavailable";
    return;
  }
  const unread = count || 0;
  if (countLabel) countLabel.textContent = unread ? unread + " unread notification" + (unread === 1 ? "" : "s") : "You're all caught up.";
  if (bell) {
    bell.setAttribute("aria-label", unread ? "Notifications, " + unread + " unread" : "Notifications");
    bell.title = unread ? unread + " unread notifications" : "Notifications";
    bell.textContent = unread > 0 ? "🔔 " + (unread > 99 ? "99+" : unread) : "🔔";
  }
}
async function openAmoraNotification(notification, user) {
  const markRead = async () => {
    if (notification.read_at) return;
    const { error } = await supabase.from("notifications")
      .update({ read_at: new Date().toISOString() })
      .eq("id", notification.id).eq("user_id", user.id).is("read_at", null);
    if (error) throw error;
    notification.read_at = new Date().toISOString();
    await refreshAmoraUnreadCount(user);
  };

  try {
    await markRead();
    const routes = {
      new_match: "discover",
      new_message: "messages",
      moment_like: "moments",
      moment_comment: "moments",
      community_post: "communities",
      community_join: "communities",
      event_rsvp: "events",
      event_cancelled: "events",
      music_share: "music-discovery"
    };
    const page = routes[notification.type];
    if (!page) {
      showToast("This notification has no linked destination yet.");
      return;
    }
    navigate(page);

    if (page === "moments") {
      const { data: { user: currentUser } } = await supabase.auth.getUser();
      await loadMoments(currentUser);
      if (notification.moment_id) {
        const target = document.querySelector('[data-moment-id="' + CSS.escape(notification.moment_id) + '"]');
        target?.scrollIntoView({ behavior: "smooth", block: "center" });
        target?.classList.add("moment-story-focused");
        if (target) window.setTimeout(() => target.classList.remove("moment-story-focused"), 1800);
      }
    } else if (page === "communities") {
      await loadAmoraCommunities();
      if (notification.community_id) {
        const { data: community, error } = await supabase.from("amora_communities")
          .select("id,name,slug,topic,description,created_by,created_at")
          .eq("id", notification.community_id).maybeSingle();
        if (error) throw error;
        if (community) {
          const { data: membership } = await supabase.from("amora_community_members")
            .select("community_id").eq("community_id", community.id).eq("user_id", user.id).maybeSingle();
          await openAmoraCommunity(community, !!membership);
        }
      }
    } else if (page === "events") {
      await loadAmoraEvents();
      if (notification.event_id) {
        const target = document.querySelector('[data-event-id="' + CSS.escape(notification.event_id) + '"]');
        target?.scrollIntoView({ behavior: "smooth", block: "center" });
        target?.classList.add("moment-story-focused");
      }
    } else if (page === "music-discovery") {
      await loadAmoraMusicDiscovery();
      if (notification.music_share_id) {
        const target = document.querySelector('[data-music-share-id="' + CSS.escape(notification.music_share_id) + '"]');
        target?.scrollIntoView({ behavior: "smooth", block: "center" });
        target?.classList.add("moment-story-focused");
      }
    }
  } catch (error) {
    console.error("Notification destination error:", error);
    showToast(error.message || "Could not open this notification.");
  }
}

async function loadNotifications(user) {
  const list = document.getElementById("notificationsList");
  if (!list || !user || !supabase) return;
  list.replaceChildren();
  const loading = document.createElement("p");
  loading.textContent = "Loading your notifications…";
  list.append(loading);
  // Select all available columns so older pre-launch database snapshots can
  // still render while the optional deep-link migration chain is being tested.
  const { data, error } = await supabase.from("notifications")
    .select("*")
    .eq("user_id", user.id)
    .order("created_at", { ascending: false })
    .limit(30);
  if (error) {
    console.error("Notifications error:", error);
    list.textContent = "Notifications could not be loaded. Please refresh and try again.";
    showToast(error.message || "Could not load notifications.");
    return;
  }
  list.replaceChildren();
  await refreshAmoraUnreadCount(user);
  await setupAmoraNotificationChannel(user);
  if (!data || data.length === 0) {
    list.textContent = "You have no notifications yet.";
    return;
  }
  const { data: displayPrefs } = await supabase.from("member_notification_preferences")
    .select("group_notifications").eq("user_id", user.id).maybeSingle();
  const groupEnabled = displayPrefs?.group_notifications !== false;
  const categoryLabels = {
    new_match: "Likes & matches", new_message: "Messages",
    moment_like: "Moments", moment_comment: "Moments",
    community_post: "Communities & events", community_join: "Communities & events",
    event_rsvp: "Communities & events", event_cancelled: "Communities & events",
    music_share: "Music discovery"
  };
  const grouped = new Map();
  for (const notification of data) {
    const key = groupEnabled ? (categoryLabels[notification.type] || "Amora updates") : "All notifications";
    if (!grouped.has(key)) grouped.set(key, []);
    grouped.get(key).push(notification);
  }
  for (const [groupName, groupItems] of grouped) {
    const group = document.createElement("section");
    group.className = "amora-notification-group";
    const groupHeading = document.createElement("h3");
    groupHeading.textContent = groupName + (groupEnabled && groupItems.length > 1 ? " · " + groupItems.length : "");
    group.append(groupHeading);
    for (const notification of groupItems) {
    const item = document.createElement("article");
    item.className = "notification-item" + (notification.read_at ? " is-read" : " is-unread");
    const title = document.createElement("h4");
    title.textContent = notification.title || "Amora update";
    const body = document.createElement("p");
    body.textContent = notification.body || "";
    const date = document.createElement("small");
    date.textContent = new Date(notification.created_at).toLocaleString();
    const open = document.createElement("button");
    open.type = "button";
    open.className = "btn primary";
    open.textContent = "Open";
    open.addEventListener("click", () => openAmoraNotification(notification, user));
    item.append(title, body, date, open);
    if (!notification.read_at) {
      const button = document.createElement("button");
      button.type = "button";
      button.className = "btn secondary";
      button.textContent = "Mark as read";
      button.addEventListener("click", async () => {
        button.disabled = true;
        const { error: updateError } = await supabase.from("notifications")
          .update({ read_at: new Date().toISOString() })
          .eq("id", notification.id).eq("user_id", user.id).is("read_at", null);
        if (updateError) {
          button.disabled = false;
          showToast(updateError.message || "Could not mark notification as read.");
          return;
        }
        await loadNotifications(user);
      });
      item.append(button);
    }
    group.append(item);
    }
    list.append(group);
  }
}
document.getElementById("amoraRefreshNotifications")?.addEventListener("click", async () => {
  const { data: { user }, error } = await supabase.auth.getUser();
  if (error || !user) { showToast("Please log in to view notifications."); return; }
  await loadNotifications(user);
});
document.getElementById("amoraMarkAllNotificationsRead")?.addEventListener("click", async event => {
  const button = event.currentTarget;
  button.disabled = true;
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("Please log in to continue.");
    const { error } = await supabase.from("notifications")
      .update({ read_at: new Date().toISOString() })
      .eq("user_id", user.id).is("read_at", null);
    if (error) throw error;
    await loadNotifications(user);
    showToast("All notifications marked as read.");
  } catch (error) {
    showToast(error.message || "Could not update notifications.");
  } finally { button.disabled = false; }
});
// VIEW NOTIFICATIONS BUTTON
const viewNotificationsButton =
  document.getElementById("viewNotificationsButton");

viewNotificationsButton?.addEventListener("click", async () => {
  if (!authReady) {
    showToast("Please wait while Amora connects.");
    return;
  }

  const {
    data: { session },
    error
  } = await supabase.auth.getSession();

  if (error || !session?.user) {
    showToast("Please log in to view notifications.");
    return;
  }

  navigate("notifications");
  await loadNotifications(session.user);
});
// Open the dedicated notifications page from the top bell.
document.querySelector(".notification-icon")?.addEventListener("click", async event => {
  event.preventDefault();
  event.stopPropagation();
  if (!authReady) {
    showToast("Please wait while Amora connects.");
    return;
  }
  const { data: { session }, error } = await supabase.auth.getSession();
  if (error || !session?.user) {
    showToast("Please log in to view notifications.");
    return;
  }
  navigate("notifications");
  await loadNotifications(session.user);
});
// AMORA MOMENTS - SHARE PHOTO OR VIDEO
const momentPostButton = document.getElementById("momentPostButton");

momentPostButton?.addEventListener("click", async () => {
  if (!authReady) {
    showToast("Please wait while Amora connects.");
    return;
  }

  const fileInput = document.getElementById("momentMedia");
  const captionInput = document.getElementById("momentCaption");
  const status = document.getElementById("momentsStatus");

  const file = fileInput?.files?.[0];
  const caption = captionInput?.value.trim() || "";

  if (!file) {
    showToast("Please choose a photo or video first.");
    return;
  }

  const allowedTypes = [
    "image/jpeg",
    "image/png",
    "image/webp",
    "image/gif",
    "video/mp4",
    "video/webm",
    "video/quicktime"
  ];

  if (!allowedTypes.includes(file.type)) {
    showToast("Choose a supported photo or video.");
    return;
  }

  if (file.size > 50 * 1024 * 1024) {
    showToast("Your file must be smaller than 50 MB.");
    return;
  }

  try {
    const { data: { user } } = await supabase.auth.getUser();

    if (!user) {
      showToast("Please log in before sharing a Moment.");
      navigate("login");
      return;
    }

    momentPostButton.disabled = true;
    momentPostButton.textContent = "Uploading…";

    const extension = file.name.split(".").pop().toLowerCase();
    const filePath = `${user.id}/${crypto.randomUUID()}.${extension}`;

    const { error: uploadError } = await supabase.storage
      .from("moments")
      .upload(filePath, file, {
        contentType: file.type,
        upsert: false
      });

    if (uploadError) throw uploadError;

    const { error: insertError } = await supabase
      .from("moments")
      .insert({
        user_id: user.id,
        media_path: filePath,
        media_type: file.type.startsWith("video/") ? "video" : "image",
        caption,
        moderation_status: "pending"
      });

    if (insertError) {
      await supabase.storage.from("moments").remove([filePath]);
      throw insertError;
    }

    fileInput.value = "";
    const fileNameDisplay = document.getElementById("momentFileName");
if (fileNameDisplay) fileNameDisplay.textContent = "No file selected";
    captionInput.value = "";

    if (status) {
      status.textContent =
        "Your Moment was submitted and is awaiting moderation.";
    }

    showToast("Moment submitted successfully!");
    await loadMoments(user);

  } catch (error) {
    console.error("Moment upload error:", error);
    showToast(error.message || "Could not share your Moment.");

  } finally {
    momentPostButton.disabled = false;
    momentPostButton.textContent = "➤ Post Moment";
  }
});
// OPEN MEMBER PROFILE FROM MOMENT
function openMomentMemberProfile(profile) {
  document.querySelector(".moment-member-modal")?.remove();

  const overlay = document.createElement("div");
  overlay.className = "moment-member-modal";

  const panel = document.createElement("section");
  panel.className = "moment-member-modal-card";

  const close = document.createElement("button");
  close.type = "button";
  close.textContent = "×";
  close.className = "moment-member-modal-close";
  close.onclick = () => overlay.remove();

  const avatar = document.createElement(profile.avatar_url ? "img" : "div");
  avatar.className = "moment-member-avatar";

  if (profile.avatar_url) {
    avatar.src = profile.avatar_url;
    avatar.alt = "Member profile photo";
  } else {
    avatar.textContent = (profile.display_name || "A").charAt(0);
  }

  const name = document.createElement("h3");
  name.textContent = profile.display_name || "Amora member";

  const username = document.createElement("p");
  username.textContent = profile.username ? "@" + profile.username : "";

  const bio = document.createElement("p");
  bio.textContent = profile.bio || "No bio added yet.";

  panel.append(close, avatar, name, username, bio);

  if (profile.country) {
    const country = document.createElement("p");
    country.textContent = profile.country;
    panel.append(country);
  }

  overlay.append(panel);

  overlay.onclick = event => {
    if (event.target === overlay) overlay.remove();
  };

  document.body.append(overlay);
}
function openMomentMemberList(profiles, heading) {
  document.querySelector(".moment-member-modal")?.remove();

  const overlay = document.createElement("div");
  overlay.className = "moment-member-modal";

  const panel = document.createElement("section");
  panel.className = "moment-member-modal-card";

  const close = document.createElement("button");
  close.type = "button";
  close.textContent = "×";
  close.className = "moment-member-modal-close";
  close.onclick = () => overlay.remove();

  const title = document.createElement("h3");
  title.textContent = heading;

  panel.append(close, title);

  if (!profiles.length) {
    const empty = document.createElement("p");
    empty.textContent = "No visible member profiles to show.";
    panel.append(empty);
  }

  profiles.forEach(profile => {
    const member = document.createElement("button");
    member.type = "button";
    member.className = "moment-member-list-item";
const avatar = document.createElement(
  profile.avatar_url ? "img" : "div"
);
avatar.className = "moment-member-avatar";

if (profile.avatar_url) {
  avatar.src = profile.avatar_url;
  avatar.alt = "Member profile photo";
} else {
  avatar.textContent = (profile.display_name || "A").charAt(0);
}
    const name = document.createElement("span");
    name.textContent = profile.display_name || "Amora member";

    const username = document.createElement("small");
    username.textContent = profile.username ? "@" + profile.username : "";

    member.append(avatar, name, username);

    member.onclick = () => {
      overlay.remove();
      openMomentMemberProfile(profile);
    };

    panel.append(member);
  });

  overlay.append(panel);
  overlay.onclick = event => {
    if (event.target === overlay) overlay.remove();
  };

  document.body.append(overlay);
    }
// LOAD AMORA MOMENTS WITH LIKES AND COMMENTS
async function loadMoments(user) {
  window.amoraCurrentUserId = user?.id || null;
  const feed = document.getElementById("momentsFeed");
  const status = document.getElementById("momentsStatus");

  if (!feed || !status) return;

  feed.replaceChildren();

  if (!user) {
    status.textContent = "Log in to view and share Moments.";
    return;
  }

  status.textContent = "Loading Moments…";

  try {
    const { data: moments, error } = await supabase
      .from("moments")
      .select("id, user_id, media_path, media_type, caption, created_at, expires_at")
      .gt("expires_at", new Date().toISOString())
      .order("created_at", { ascending: false })
      .limit(60);

    if (error) throw error;

    if (!moments || moments.length === 0) {
      if (document.getElementById("momentsStoriesBar")) document.getElementById("momentsStoriesBar").replaceChildren();
      status.textContent = "No active Moments right now. Be the first to share one!";
      return;
    }

    const storiesBar = document.getElementById("momentsStoriesBar");
    if (storiesBar) {
      storiesBar.replaceChildren();
      const ownerIds = [...new Set(moments.map(item => item.user_id))];
      const { data: storyProfiles, error: storyProfilesError } = await supabase
        .from("profiles")
        .select("id, username, display_name, avatar_url")
        .in("id", ownerIds);
      if (storyProfilesError) throw storyProfilesError;
      const storyProfileMap = new Map((storyProfiles || []).map(profile => [profile.id, profile]));
      const storyGroups = new Map();
      for (const item of moments) {
        if (!storyGroups.has(item.user_id)) storyGroups.set(item.user_id, []);
        storyGroups.get(item.user_id).push(item);
      }
      for (const [ownerId, ownerStories] of storyGroups) {
        const profile = storyProfileMap.get(ownerId);
        const storyButton = document.createElement("button");
        storyButton.type = "button";
        storyButton.className = "moment-story-chip" + (ownerId === user.id ? " own-story" : "");
        storyButton.setAttribute("aria-label", (ownerId === user.id ? "Your story" : (profile?.display_name || "Member") + " story") + ", " + ownerStories.length + " active Moments");
        const ring = document.createElement("span");
        ring.className = "moment-story-ring";
        const avatar = profile?.avatar_url ? document.createElement("img") : document.createElement("span");
        avatar.className = "moment-story-avatar";
        if (profile?.avatar_url) {
          avatar.src = profile.avatar_url;
          avatar.alt = "";
          avatar.loading = "lazy";
        } else {
          avatar.textContent = (profile?.display_name || profile?.username || "A").charAt(0).toUpperCase();
        }
        ring.append(avatar);
        const label = document.createElement("span");
        label.className = "moment-story-label";
        label.textContent = ownerId === user.id ? "Your story" : (profile?.display_name || (profile?.username ? "@" + profile.username : "Member"));
        const count = document.createElement("small");
        count.textContent = ownerStories.length + (ownerStories.length === 1 ? " Moment" : " Moments");
        storyButton.append(ring, label, count);
        storyButton.addEventListener("click", () => {
          const firstCard = feed.querySelector('.moment-card[data-moment-id="' + ownerStories[0].id + '"]');
          firstCard?.scrollIntoView({ behavior: "smooth", block: "center" });
          if (firstCard) {
            firstCard.classList.add("moment-story-focused");
            window.setTimeout(() => firstCard.classList.remove("moment-story-focused"), 1400);
          }
        });
        storiesBar.append(storyButton);
      }
    }

    for (const moment of moments) {
      const { data: signed, error: urlError } = await supabase.storage
        .from("moments")
        .createSignedUrl(moment.media_path, 86400);

      if (urlError) {
        console.error("Moment media error:", urlError);
        continue;
      }

      const card = document.createElement("article");
      card.className = "moment-card";
      card.dataset.momentId = moment.id;
card.dataset.mediaType = moment.media_type;
card.dataset.userId = moment.user_id;
card.dataset.momentId = moment.id;
      const media = moment.media_type === "video"
        ? document.createElement("video")
        : document.createElement("img");

      media.src = signed.signedUrl;

      if (moment.media_type === "video") {
        media.controls = true;
        media.playsInline = true;
      } else {
        media.alt = "Amora Moment";
        media.loading = "lazy";
      }

      card.append(media);

      if (moment.caption) {
        const caption = document.createElement("p");
        caption.textContent = moment.caption;
        card.append(caption);
      }

      const date = document.createElement("small");
      date.textContent = new Date(moment.created_at).toLocaleString();
      const expiry = document.createElement("small");
      const remainingMs = new Date(moment.expires_at).getTime() - Date.now();
      const remainingHours = Math.max(0, Math.ceil(remainingMs / 3600000));
      expiry.className = "moment-expiry-label";
      expiry.textContent = remainingHours <= 1 ? "Expires in less than 1 hour" : "Expires in " + remainingHours + " hours";
      card.append(date, expiry);

// LOAD LIKES
const { data: likes, error: likesError } = await supabase
  .from("moment_likes")
  .select("user_id")
  .eq("moment_id", moment.id);

if (likesError) throw likesError;

const liked = likes.some(item => item.user_id === user.id);

const actions = document.createElement("div");
actions.className = "moment-actions";
// DELETE OWN MOMENT
if (moment.user_id === user.id) {
  const deleteButton = document.createElement("button");
  deleteButton.type = "button";
  deleteButton.className = "moment-like-button";
  deleteButton.textContent = "🗑️ Delete post";

  deleteButton.addEventListener("click", async () => {
    if (!confirm("Are you sure you want to delete this post?")) return;

    deleteButton.disabled = true;

    try {
      const { error } = await supabase
        .from("moments")
        .delete()
        .eq("id", moment.id)
        .eq("user_id", user.id);

      if (error) throw error;

      await supabase.storage
        .from("moments")
        .remove([moment.media_path]);

      showToast("Post deleted.");
      await loadMoments(user);
    } catch (error) {
      console.error("Delete Moment error:", error);
      showToast(error.message || "Could not delete post.");
      deleteButton.disabled = false;
    }
  });

  actions.append(deleteButton);
                 }
const likeButton = document.createElement("button");
likeButton.className = "moment-like-button";
likeButton.textContent = `${liked ? "❤️ Liked" : "🤍 Like"} (${likes.length})`;

if (liked) likeButton.classList.add("liked");

likeButton.addEventListener("click", async () => {
  likeButton.disabled = true;

  try {
    if (liked) {
      const { error } = await supabase
        .from("moment_likes")
        .delete()
        .eq("moment_id", moment.id)
        .eq("user_id", user.id);

      if (error) throw error;
    } else {
      const { error } = await supabase
        .from("moment_likes")
        .insert({
          moment_id: moment.id,
          user_id: user.id
        });

      if (error) throw error;
    }

    await loadMoments(user);
  } catch (error) {
    console.error("Like error:", error);
    showToast(error.message || "Could not update like.");
    likeButton.disabled = false;
  }
});

actions.append(likeButton);

const whoLikedButton = document.createElement("button");
whoLikedButton.type = "button";
whoLikedButton.className = "moment-like-button";
whoLikedButton.textContent = `Who liked (${likes.length})`;

whoLikedButton.addEventListener("click", async () => {
  const ids = [...new Set(likes.map(item => item.user_id))];

  if (!ids.length) {
    openMomentMemberList([], "People who liked this Moment");
    return;
  }

  const { data: profiles, error } = await supabase
    .from("profiles")
    .select("id, username, display_name, avatar_url, bio, country")
    .in("id", ids);

  if (error) {
    showToast(error.message || "Could not load members.");
    return;
  }

  openMomentMemberList(
    profiles || [],
    "People who liked this Moment"
  );
});

actions.append(whoLikedButton);
card.append(actions);
      // LOAD COMMENTS
      const commentsBox = document.createElement("div");
      commentsBox.className = "moment-comments";

      const commentsTitle = document.createElement("strong");
      commentsTitle.textContent = "Comments";
      commentsBox.append(commentsTitle);

      const { data: comments, error: commentsError } = await supabase
        .from("moment_comments")
        .select("id, user_id, content, created_at")
        .eq("moment_id", moment.id)
        .order("created_at", { ascending: true });

      if (commentsError) throw commentsError;

      const commentUserIds = [...new Set(
  comments.map(comment => comment.user_id)
)];

const { data: commentProfiles, error: profileError } = commentUserIds.length
  ? await supabase
      .from("profiles")
      .select("id, username, display_name, avatar_url, bio, country")
      .in("id", commentUserIds)
  : { data: [], error: null };

if (profileError) throw profileError;

const commentProfileMap = new Map(
  (commentProfiles || []).map(profile => [profile.id, profile])
);

comments.forEach(comment => {
  const profile = commentProfileMap.get(comment.user_id);

  const item = document.createElement("div");
  item.className = "moment-comment";

  const memberButton = document.createElement("button");
  memberButton.type = "button";
  memberButton.className = "moment-comment-member";

  const avatar = document.createElement(
    profile?.avatar_url ? "img" : "div"
  );
  avatar.className = "moment-member-avatar";

  if (profile?.avatar_url) {
    avatar.src = profile.avatar_url;
    avatar.alt = "Member profile photo";
  } else {
    avatar.textContent = (profile?.display_name || "A").charAt(0);
  }

  const memberName = document.createElement("span");
  memberName.textContent = profile
    ? `${profile.display_name || "Amora member"}${profile.username ? " @" + profile.username : ""}`
    : "Amora member";

  memberButton.append(avatar, memberName);

  if (profile) {
    memberButton.addEventListener("click", () => {
      openMomentMemberProfile(profile);
    });
  }

  const content = document.createElement("p");
  content.textContent = comment.content;

  item.append(memberButton, content);
  commentsBox.append(item);
});

      // ADD COMMENT FORM
      const commentForm = document.createElement("form");

      const commentInput = document.createElement("input");
      commentInput.type = "text";
      commentInput.maxLength = 500;
      commentInput.placeholder = "Write a comment...";
      commentInput.required = true;

      const commentButton = document.createElement("button");
      commentButton.type = "submit";
      commentButton.textContent = "Send";

      commentForm.append(commentInput, commentButton);

      commentForm.addEventListener("submit", async event => {
        event.preventDefault();

        const content = commentInput.value.trim();
        if (!content) return;

        commentButton.disabled = true;

        try {
          const { error } = await supabase
            .from("moment_comments")
            .insert({
              moment_id: moment.id,
              user_id: user.id,
              content,
              moderation_status: "pending"
            });

          if (error) throw error;

          showToast("Comment submitted for moderation.");
          await loadMoments(user);
        } catch (error) {
          console.error("Comment error:", error);
          showToast(error.message || "Could not submit comment.");
          commentButton.disabled = false;
        }
      });

      commentsBox.append(commentForm);
      card.append(commentsBox);
      feed.append(card);
    }

    status.textContent = "Latest Amora Moments";

  } catch (error) {
    console.error("Moments feed error:", error);
    status.textContent = "Could not load Moments. Please try again.";
  }
}
// AMORA MOMENTS - FILE NAME AND FEED FILTERS
const momentMediaInput = document.getElementById("momentMedia");
const momentFileName = document.getElementById("momentFileName");

momentMediaInput?.addEventListener("change", () => {
  const file = momentMediaInput.files?.[0];
  if (momentFileName) {
    momentFileName.textContent = file
      ? file.name
      : "No file selected";
  }
});

document.querySelectorAll("[data-moment-filter]").forEach(button => {
  button.addEventListener("click", () => {
    const filter = button.dataset.momentFilter;

    document.querySelectorAll("[data-moment-filter]").forEach(item => {
      item.classList.toggle("active", item === button);
    });

    document.querySelectorAll("#momentsFeed .moment-card").forEach(card => {
      const isMine = card.dataset.userId === window.amoraCurrentUserId;
      const matches =
        filter === "all" ||
        (filter === "image" && card.dataset.mediaType === "image") ||
        (filter === "video" && card.dataset.mediaType === "video") ||
        (filter === "mine" && isMine);

      card.hidden = !matches;
    });
  });
});
// PROFILE PHOTO PREVIEW
const profilePhotoInput = document.getElementById("profilePhoto");
const profilePhotoPreview = document.getElementById("profilePhotoPreview");
let profilePhotoPreviewUrl = null;

profilePhotoInput?.addEventListener("change", () => {
  const file = profilePhotoInput.files?.[0];
  if (!file || !profilePhotoPreview) return;

  if (!["image/jpeg", "image/png", "image/webp"].includes(file.type)) {
    profilePhotoInput.value = "";
    showToast("Please choose a JPG, PNG or WEBP photo.");
    return;
  }

  if (file.size > 5 * 1024 * 1024) {
    profilePhotoInput.value = "";
    showToast("Your photo must be smaller than 5 MB.");
    return;
  }

  if (profilePhotoPreviewUrl) {
    URL.revokeObjectURL(profilePhotoPreviewUrl);
  }

  profilePhotoPreviewUrl = URL.createObjectURL(file);
  profilePhotoPreview.src = profilePhotoPreviewUrl;
  profilePhotoPreview.style.display = "block";

  const placeholder = document.querySelector(".profile-avatar-placeholder");
  if (placeholder) placeholder.style.display = "none";
});

const profileForm = document.getElementById("profileForm");

profileForm?.addEventListener("submit", async event => {
  event.preventDefault();

  if (!authReady) {
    showToast("Please wait while Amora connects.");
    return;
  }

  const saveButton = profileForm.querySelector('button[type="submit"]');
  const originalButtonText = saveButton?.textContent || "Save Profile";

  if (saveButton) {
    saveButton.disabled = true;
    saveButton.textContent = "Saving...";
  }

  try {
    const { data: { user } } = await supabase.auth.getUser();

    if (!user) {
      showToast("Please log in before saving your profile.");
      navigate("login");
      return;
    }

    const displayName = document.getElementById("profileDisplayName").value.trim();
    const username = document.getElementById("profileUsername").value.trim().toLowerCase();
    const bio = document.getElementById("profileBio").value.trim();

    if (!displayName || displayName.length > 40) {
      throw new Error("Display name is required and must be 40 characters or fewer.");
    }

    if (!/^[a-z0-9_]{3,20}$/.test(username)) {
      throw new Error("Username must be 3–20 characters using lowercase letters, numbers or underscores.");
    }

    if (bio.length > 300) {
      throw new Error("Your bio must be 300 characters or fewer.");
    }

    document.getElementById("profileUsername").value = username;

    const { data: existing, error: existingError } = await supabase
      .from("profiles")
      .select("avatar_url")
      .eq("id", user.id)
      .maybeSingle();

    if (existingError) throw existingError;

    let avatarUrl = existing?.avatar_url || null;
    const photo = profilePhotoInput?.files?.[0];

    if (photo) {
      const extension = photo.type === "image/jpeg" ? "jpg" : photo.type.split("/")[1];
      const filePath = `${user.id}/profile-${Date.now()}.${extension}`;

      const { error: uploadError } = await supabase.storage
        .from("avatars")
        .upload(filePath, photo, {
          upsert: false,
          contentType: photo.type
        });

      if (uploadError) throw uploadError;

      const { data: publicUrl } = supabase.storage
        .from("avatars")
        .getPublicUrl(filePath);

      avatarUrl = publicUrl.publicUrl;
    }

    const updates = {
      display_name: displayName,
      username,
      bio,
      country: document.getElementById("profileCountry").value.trim(),
      visibility: document.getElementById("profileVisibility").value,
      is_discoverable: document.getElementById("profileDiscoverable").checked,
      avatar_url: avatarUrl
    };

    const { data: savedProfile, error: saveError } = await supabase
      .from("profiles")
      .update(updates)
      .eq("id", user.id)
      .select("display_name, username, bio, country, visibility, is_discoverable, avatar_url")
      .single();


    const cleanTags = (value, max) => [...new Set(value.split(",").map(item => item.trim().toLowerCase().replace(/[^a-z0-9 -]/g, "").slice(0, 32)).filter(Boolean))].slice(0, max);
    const preferredIntentions = [];
    if (document.getElementById("matchSeekSerious").checked) preferredIntentions.push("serious");
    if (document.getElementById("matchSeekCasual").checked) preferredIntentions.push("casual");
    if (!preferredIntentions.length) throw new Error("Choose at least one dating intention you are open to.");
    const preferredGendersToSave = [...document.getElementById("matchPreferredGenders").selectedOptions].map(option => option.value);
    if (!preferredGendersToSave.length) throw new Error("Choose at least one gender preference.");
    const birthDateToSave = document.getElementById("matchBirthDate").value || null;
    if (birthDateToSave) {
      const birthDate = new Date(birthDateToSave + "T00:00:00");
      const today = new Date();
      let age = today.getFullYear() - birthDate.getFullYear();
      if (today.getMonth() < birthDate.getMonth() || (today.getMonth() === birthDate.getMonth() && today.getDate() < birthDate.getDate())) age--;
      if (!Number.isFinite(age) || age < 18) throw new Error("Amora is for adults aged 18 and over.");
    }
    const intention = document.getElementById("matchIntention").value || null;
    const matchDetails = {
      user_id: user.id,
      gender: document.getElementById("matchGender").value || null,
      birth_date: birthDateToSave,
      preferred_genders: preferredGendersToSave,
      relationship_intention: intention,
      preferred_intentions: preferredIntentions,
      interests: cleanTags(document.getElementById("matchInterests").value, 12),
      lifestyle_tags: cleanTags(document.getElementById("matchLifestyle").value, 8),
      personality_answers: {
        weekend: document.getElementById("matchWeekend").value || null,
        communication: document.getElementById("matchCommunication").value || null,
        pace: document.getElementById("matchPace").value || null
      },
      updated_at: new Date().toISOString()
    };
    const { error: matchSaveError } = await supabase
      .from("member_match_profiles")
      .upsert(matchDetails, { onConflict: "user_id" });
    if (matchSaveError) { console.warn("Compatibility details were not saved; apply the matching migration to activate this feature.", matchSaveError); showToast("Your profile was saved. Matching details will activate after the database setup."); }
    const publicProfileDetails = {
      user_id: user.id,
      favorite_music: document.getElementById("profileFavoriteMusic").value.trim(),
      education: document.getElementById("profileEducation").value.trim(),
      occupation: document.getElementById("profileOccupation").value.trim(),
      languages: cleanTags(document.getElementById("profileLanguages").value, 10),
      prompt_one: document.getElementById("profilePromptOne").value,
      prompt_one_answer: document.getElementById("profilePromptOneAnswer").value.trim(),
      prompt_two: document.getElementById("profilePromptTwo").value,
      prompt_two_answer: document.getElementById("profilePromptTwoAnswer").value.trim(),
      updated_at: new Date().toISOString()
    };
    const { error: detailsError } = await supabase.from("member_profile_public_details").upsert(publicProfileDetails, { onConflict: "user_id" });
    if (detailsError) throw detailsError;
    await saveAmoraProfileMedia(user.id);

    if (saveError) {
      if (saveError.code === "23505") {
        throw new Error("That username is already taken. Please choose another.");
      }
      throw saveError;
    }

    if (!savedProfile) {
      throw new Error("Amora could not confirm the saved profile. Please try again.");
    }

    await loadMyProfile(user);
    await loadDiscover(user);

    if (photo && profilePhotoInput) profilePhotoInput.value = "";

    showToast("Your Amora profile has been saved!");
  } catch (error) {
    console.error("Profile saving error:", error);
    showToast(error.message || "Could not save your profile.");
  } finally {
    if (saveButton) {
      saveButton.disabled = false;
      saveButton.textContent = originalButtonText;
    }
  }
});
let presenceChannel = null;
let onlineUserIds = new Set();

async function startPresence(user) {
  if (!user || !supabase) return;

  if (presenceChannel) {
    await supabase.removeChannel(presenceChannel);
    presenceChannel = null;
  }

  presenceChannel = supabase.channel("amora:online", {
    config: {
      private: true,
      presence: {
        key: user.id
      }
    }
  });

  presenceChannel
    .on("presence", { event: "sync" }, () => {
      onlineUserIds = new Set(
        Object.keys(presenceChannel.presenceState())
      );

      loadDiscover(user);
      loadLikedMemberHighlights(user);
    })
    .subscribe(async status => {
      if (status === "SUBSCRIBED") {
        await presenceChannel.track({
          user_id: user.id,
          online_at: new Date().toISOString()
        });
      }
    });
}
async function loadAmoraStaffAccess(user) {
  amoraStaffPermissions = [];
  if (!user || !supabase || amoraVerificationAdmin) {
    updateAmoraAccess(user || null);
    return;
  }
  try {
    const { data, error } = await supabase.rpc("get_amora_staff_access");
    if (error) throw error;
    amoraStaffPermissions = Array.isArray(data) ? data : [];
  } catch (error) {
    console.warn("Amora staff permissions could not be loaded.", error);
  }
  updateAmoraAccess(user);
}

// SUPABASE AUTHENTICATION
async function startAuth() {
  try {
    const { createClient } = await import(
      "https://esm.sh/@supabase/supabase-js@2.57.0"
    );

    supabase = createClient(
      "https://lirnvuitsjiwpumaugev.supabase.co",
      "sb_publishable_nZfiNTU0DuuAdXal_tP9aQ_4Qi1v9G6",
      {
        auth: {
          persistSession: true,
          autoRefreshToken: true,
          detectSessionInUrl: true
        }
      }
    );

    authReady = true;
    await loadAmoraPublicSettings();

    const {
      data: { session }
    } = await supabase.auth.getSession();

    updateAmoraAccess(session?.user || null);
    const recoveryLink = window.location.hash.includes("type=recovery")
      || new URLSearchParams(window.location.search).get("type") === "recovery";
    if (recoveryLink) window.history.replaceState({}, "", window.location.pathname);
    if (recoveryLink) {
      const requestForm = document.getElementById("amoraPasswordResetRequestForm");
      const recoveryForm = document.getElementById("amoraPasswordRecoveryForm");
      if (session?.user) {
        if (requestForm) requestForm.hidden = true;
        if (recoveryForm) recoveryForm.hidden = false;
      } else {
        const status = document.getElementById("amoraPasswordResetRequestStatus");
        if (status) status.textContent = "This reset link is invalid or expired. Request a new link below.";
      }
    }
    let savedPage = "home";
    try {
      savedPage = localStorage.getItem("amoraLastPage") || "home";
    } catch (error) {
      console.warn("Could not restore the last Amora page.", error);
    }
    const memberPublicPages = ["home", "login", "signup", "password-recovery"];
    const pushPages = ["notifications", "discover", "messages", "moments", "communities", "events", "music-discovery"];
    const requestedPushPage = new URLSearchParams(window.location.search).get("amoraPushPage");
    const pageToRestore = recoveryLink
      ? "password-recovery"
      : session?.user
        ? (pushPages.includes(requestedPushPage) ? requestedPushPage : (memberPublicPages.includes(savedPage) ? "discover" : savedPage))
        : (memberPublicPages.includes(savedPage) ? savedPage : "home");
    navigate(pageToRestore);
    if (pushPages.includes(requestedPushPage)) {
      window.history.replaceState({}, "", window.location.pathname + window.location.hash);
    }
    if (session?.user) {
      showToast("You're signed in to Amora.");
    }

    await loadDiscover(session?.user || null);
    if (session?.user) {
      await refreshAmoraUnreadCount(session.user);
      await startPresence(session.user);
    }
    if (session?.user) {
  await loadMatchedConversations(session.user);
  await loadReadReceiptPreference(session.user);
    } else {
      await loadReadReceiptPreference(null);
    }
    await loadMyProfile(session?.user || null);
    await loadIdentityVerification(session?.user || null);
    await loadPhoneVerification();
    await loadAdminVerification(session?.user || null);
    await loadAmoraStaffAccess(session?.user || null);
    await loadProfileSkins(session?.user || null);
    await loadMoments(session?.user || null);
    await verifyMembershipPayment();
    // Verified administrators land in their private control centre on every site visit.
    if (session?.user && amoraVerificationAdmin) navigate("admin-dashboard");
    else if (session?.user && amoraStaffPermissions.includes("support")) {
      navigate("staff-dashboard");
      await refreshAmoraAdminSupport("amoraStaff");
    }

    supabase.auth.onAuthStateChange(async (event, sessionNow) => {
      if (event === "SIGNED_OUT") {
        amoraStaffPermissions = [];
        updateAmoraAccess(null);
        if (amoraNotificationChannel) { supabase.removeChannel(amoraNotificationChannel); amoraNotificationChannel = null; amoraNotificationUserId = null; }
        const notificationBell = document.querySelector(".notification-icon");
        if (notificationBell) { notificationBell.textContent = "🔔"; notificationBell.setAttribute("aria-label", "Notifications"); notificationBell.title = "Notifications"; }
        loadAdminVerification(null);
        loadPhoneVerification();
        navigate("home");
        if (presenceChannel) {
  supabase.removeChannel(presenceChannel);
  presenceChannel = null;
}

onlineUserIds = new Set();
        showToast("You have been signed out.");
        loadDiscover(null);
        loadProfileSkins(null);
        loadMoments(null);
        loadReadReceiptPreference(null);
        activeConversationId = null;
        activeChatPartnerId = null;
        endAmoraCall(true);
        if (amoraCallChannel) { supabase.removeChannel(amoraCallChannel); amoraCallChannel = null; amoraCallChannelReady = false; }
        if (typingChannel) {
  supabase.removeChannel(typingChannel);
  typingChannel = null;
}
        if (messageChannel) {
  supabase.removeChannel(messageChannel);
  messageChannel = null;
        }

activeChatUserId = null;
stopTypingIndicator();

if (typingSendTimeout) {
  clearTimeout(typingSendTimeout);
  typingSendTimeout = null;
}

const conversationsList =
  document.getElementById("conversationsList");

const chatMessages =
  document.getElementById("chatMessages");

const chatWindow =
  document.getElementById("chatWindow");

if (conversationsList) conversationsList.replaceChildren();
if (chatMessages) chatMessages.replaceChildren();
if (chatWindow) chatWindow.hidden = true;
      }

      if (event === "PASSWORD_RECOVERY" && sessionNow?.user) {
        const requestForm = document.getElementById("amoraPasswordResetRequestForm");
        const recoveryForm = document.getElementById("amoraPasswordRecoveryForm");
        if (requestForm) requestForm.hidden = true;
        if (recoveryForm) recoveryForm.hidden = false;
        updateAmoraAccess(sessionNow.user);
        window.history.replaceState({}, "", window.location.pathname);
        navigate("password-recovery");
        showToast("Choose a new password for your Amora account.");
      }

      if (event === "SIGNED_IN" && sessionNow?.user) {
        updateAmoraAccess(sessionNow.user);
        navigate("discover");
        startPresence(sessionNow.user);
        showToast("Welcome to Amora.");
        loadDiscover(sessionNow.user);
        refreshAmoraUnreadCount(sessionNow.user);
        loadMyProfile(sessionNow.user);
        loadIdentityVerification(sessionNow.user);
        loadPhoneVerification();
        await loadAdminVerification(sessionNow.user);
        await loadAmoraStaffAccess(sessionNow.user);
        if (amoraVerificationAdmin) navigate("admin-dashboard");
        else if (amoraStaffPermissions.includes("support")) {
          navigate("staff-dashboard");
          await refreshAmoraAdminSupport("amoraStaff");
        }
        loadMatchedConversations(sessionNow.user);
        loadReadReceiptPreference(sessionNow.user);
        loadProfileSkins(sessionNow.user);
        loadMoments(sessionNow.user);
      }
    });

  } catch (error) {
    console.error(
      "Amora authentication could not initialise:",
      error
    );

    showToast(
      "Amora sign-in could not load. Check your internet connection and refresh."
    );
  }
}

// AMORA PASSWORD BASELINE — client-side guard for the free Supabase tier.
// Supabase's breached-password database check is a paid Auth feature; this does not replace it.
function isAmoraPasswordStrong(password) {
  if (typeof password !== "string" || password.length < 12 || password.length > 128) return false;
  const characterGroups = [/[a-z]/, /[A-Z]/, /[0-9]/, /[^A-Za-z0-9]/]
    .filter(pattern => pattern.test(password)).length;
  return characterGroups >= 3 && !/(.)\1{5,}/.test(password) && !/^\s|\s$/.test(password);
}
const AMORA_PASSWORD_REQUIREMENT = "Use 12–128 characters, include at least 3 of: lowercase, uppercase, number or symbol, and avoid long repeated characters.";

// SIGNUP
signupForm.addEventListener("submit", async event => {
  event.preventDefault();

  if (!authReady) {
    showToast(
      "Secure sign-up is still loading. Please wait a moment and try again."
    );
    return;
  }

  const formData = new FormData(signupForm);

  const username = String(
    formData.get("username") || ""
  ).trim().toLowerCase();

  const displayName = String(
    formData.get("display_name") || ""
  ).trim();

  const email = String(
    formData.get("email") || ""
  ).trim();

  const password = String(
    formData.get("password") || ""
  );

  const dateOfBirth = String(
    formData.get("date_of_birth") || ""
  );

  if (!/^[a-z0-9_]{3,20}$/.test(username)) {
    showToast(
      "Username must be 3–20 characters using letters, numbers or underscores."
    );

    usernameInput.focus();
    return;
  }

  if (!isAtLeast18(dateOfBirth)) {
    showToast("Amora is for adults aged 18 and above.");

    dobInput.focus();
    return;
  }

  if (!isAmoraPasswordStrong(password)) {
    showToast(AMORA_PASSWORD_REQUIREMENT);
    signupForm.querySelector('input[name="password"]')?.focus();
    return;
  }

  // Check username availability before creating an Auth user. The database
  // trigger still enforces uniqueness to protect against simultaneous signups.
  const { data: usernameAvailable, error: usernameCheckError } = await supabase.rpc(
    "is_amora_username_available",
    { p_username: username }
  );
  if (usernameCheckError) {
    console.error("Username availability check:", usernameCheckError);
    showToast("We couldn't check that username right now. Please try again.");
    usernameInput.focus();
    return;
  }
  if (usernameAvailable !== true) {
    showToast("That username is already taken. Please choose another one.");
    usernameInput.focus();
    return;
  }

  setBusy(signupButton, true, "Create account");

  try {
    const selectedPlan =
      localStorage.getItem("amoraSelectedPlan") || "free";

    const validPlans = [
      "free",
      "plus",
      "vip",
      "premium"
    ];

    const membershipPlan = validPlans.includes(selectedPlan)
      ? selectedPlan
      : "free";

    const { data, error } = await supabase.auth.signUp({
      email,
      password,

      options: {
        // Return email-confirmation links to the exact Amora page the member signed up from.
        emailRedirectTo: window.location.origin + window.location.pathname,
        data: {
          username,
          display_name: displayName,
          date_of_birth: dateOfBirth,
          selected_plan: membershipPlan
        }
      }
    });

    if (error) throw error;

    if (data.session) {
      signupForm.reset();

      await beginMembershipCheckout(membershipPlan);

    } else {
      if (membershipPlan !== "free") {
        localStorage.setItem(
          "amoraCheckoutAfterLogin",
          membershipPlan
        );
      }

      showToast(
        "Account created. Check your email and tap the confirmation link before logging in."
      );

      signupForm.reset();
      navigate("login");
    }

  } catch (error) {
    console.error("Amora signup error:", error);

    const message = error.message || "Please try again.";

    if (
      /already registered|already exists|user already/i.test(message)
    ) {
      showToast(
        "That email may already be registered. Try logging in instead."
      );

    } else if (/username/i.test(message)) {
      showToast(
        "That username may already be taken or invalid. Choose another one."
      );

    } else {
      showToast(message);
    }

  } finally {
    setBusy(signupButton, false, "Create account");
  }
});

document.getElementById("amoraResendConfirmation")?.addEventListener("click", async event => {
  const button = event.currentTarget;
  const email = String(loginForm.querySelector('input[name="email"]')?.value || "").trim();
  const status = document.getElementById("amoraResendConfirmationStatus");
  if (!email) {
    if (status) status.textContent = "Enter your email address in the login form first.";
    return;
  }
  if (!authReady || !supabase) {
    if (status) status.textContent = "Amora is still connecting. Please try again in a moment.";
    return;
  }
  button.disabled = true;
  if (status) status.textContent = "";
  try {
    const { error } = await supabase.auth.resend({
      type: "signup",
      email,
      options: { emailRedirectTo: window.location.origin + window.location.pathname }
    });
    if (error) throw error;
    if (status) status.textContent = "If that account still needs confirmation, a new email will arrive shortly. Check your inbox and spam folder.";
    showToast("Confirmation email requested.");
  } catch (error) {
    console.warn("Amora confirmation resend request failed:", error);
    if (status) status.textContent = "Could not request a confirmation email. If you have already confirmed, log in instead; otherwise wait a moment and try again.";
  } finally { button.disabled = false; }
});

// LOGIN
loginForm.addEventListener("submit", async event => {
  event.preventDefault();

  if (!authReady) {
    showToast(
      "Secure login is still loading. Please wait a moment and try again."
    );
    return;
  }

  const formData = new FormData(loginForm);

  const email = String(
    formData.get("email") || ""
  ).trim();

  const password = String(
    formData.get("password") || ""
  );

  setBusy(loginButton, true, "Continue");

  try {
    const { error } = await supabase.auth.signInWithPassword({
      email,
      password
    });

    if (error) throw error;

    loginForm.reset();

    const pendingPlan = localStorage.getItem(
      "amoraCheckoutAfterLogin"
    );

    if (pendingPlan) {
      localStorage.removeItem("amoraCheckoutAfterLogin");

      await beginMembershipCheckout(pendingPlan);

    } else {
      showToast("You're logged in to Amora.");
      navigate("discover");
    }

  } catch (error) {
    console.error("Amora login error:", error);

    const message =
      error.message || "Please check your details and try again.";

    if (/email not confirmed/i.test(message)) {
      showToast(
        "Please confirm your email using the link we sent you, then log in."
      );

    } else if (/invalid login credentials/i.test(message)) {
      showToast(
        "Email or password is incorrect. Check your details and try again."
      );

    } else {
      showToast(message);
    }

  } finally {
    setBusy(loginButton, false, "Continue");
  }
});

// FOOTER YEAR
const yearElement = document.getElementById("year");

if (yearElement) {
  yearElement.textContent = new Date().getFullYear();
}
// AMORA INSTALL BUTTON
let deferredInstallPrompt = null;

const installButton = document.getElementById("installAppButton");

function amoraIsInstalled() {
  return window.matchMedia("(display-mode: standalone)").matches ||
    window.navigator.standalone === true;
}

if (installButton) {
  // Keep an install route visible on browsers that do not expose
  // the automatic install prompt (including iOS Safari).
  installButton.hidden = amoraIsInstalled();

  window.addEventListener("beforeinstallprompt", event => {
    event.preventDefault();
    deferredInstallPrompt = event;
    installButton.hidden = false;
    installButton.textContent = "Install Amora";
  });

  installButton.addEventListener("click", async () => {
    if (amoraIsInstalled()) {
      installButton.hidden = true;
      return;
    }

    if (deferredInstallPrompt) {
      deferredInstallPrompt.prompt();
      const choice = await deferredInstallPrompt.userChoice;

      if (choice.outcome === "accepted") {
        showToast("Amora installation started!");
      } else {
        showToast("You can install Amora whenever you're ready.");
      }

      deferredInstallPrompt = null;
      installButton.hidden = amoraIsInstalled();
      return;
    }

    const isIOS = /iphone|ipad|ipod/i.test(window.navigator.userAgent);
    if (isIOS) {
      showToast("To install Amora: tap Share, then 'Add to Home Screen'.");
    } else {
      showToast("To install Amora, open your browser menu and choose 'Install app' or 'Add to Home screen'.");
    }
  });

  window.addEventListener("appinstalled", () => {
    installButton.hidden = true;
    deferredInstallPrompt = null;
    showToast("Amora has been installed!");
  });
}
// SERVICE WORKER
if (
  "serviceWorker" in navigator &&
  location.protocol.startsWith("http")
) {
  window.addEventListener("load", () => {
    navigator.serviceWorker
     .register("./service-worker.js?v=29") 
      .catch(() => {});
  });
}

// AMORA APPEARANCE: only Light and Dark modes
function applyAmoraTheme(theme, persist = true) {
  // Amora now uses a consistent dark dating-app appearance across all sections.
  const selected = "dark";
  document.documentElement.setAttribute("data-amora-theme", selected);
  document.querySelectorAll("[data-amora-theme]").forEach(button => {
    if (button.tagName !== "BUTTON") return;
    const active = button.dataset.amoraTheme === selected;
    button.setAttribute("aria-pressed", String(active));
    button.classList.toggle("is-selected", active);
  });
  const themeColor = document.querySelector('meta[name="theme-color"]');
  if (themeColor) themeColor.content = "#101014";
  if (persist) {
    try { localStorage.setItem("amoraTheme", selected); }
    catch (error) { console.warn("Could not save Amora appearance.", error); }
  }
}

document.addEventListener("click", event => {
  const choice = event.target.closest("button[data-amora-theme]");
  if (choice) applyAmoraTheme(choice.dataset.amoraTheme);
});

(function initializeAmoraTheme() {
  const appearanceVersion = "4";
  try {
    localStorage.setItem("amoraTheme", "dark");
    localStorage.setItem("amoraAppearanceVersion", appearanceVersion);
  } catch (error) {
    console.warn("Could not save Amora appearance.", error);
  }
  applyAmoraTheme("dark", false);
})();

// START APPLICATION
startAuth();


/* Resize the entire active conversation to Android's visible viewport. */
(function setupAmoraKeyboardLayout(){
  const root=document.documentElement;
  let frame=0;
  const updateVisibleViewport=()=>{
    cancelAnimationFrame(frame);
    frame=requestAnimationFrame(()=>{
      const vv=window.visualViewport;
      const height=Math.round(vv ? vv.height : window.innerHeight);
      const top=Math.round(vv ? vv.offsetTop : 0);
      root.style.setProperty("--amora-visible-height",height+"px");
      root.style.setProperty("--amora-visible-top",top+"px");
      const chat=document.querySelector("#messages.chat-view-active");
      if(chat){
        chat.style.height=height+"px";
        chat.style.top=top+"px";
      }
      if(document.activeElement?.id==="messageInput"){
        const messages=document.getElementById("chatMessages");
        if(messages) messages.scrollTop=messages.scrollHeight;
      }
    });
  };
  window.visualViewport?.addEventListener("resize",updateVisibleViewport,{passive:true});
  window.visualViewport?.addEventListener("scroll",updateVisibleViewport,{passive:true});
  window.addEventListener("resize",updateVisibleViewport,{passive:true});
  document.addEventListener("focusin",event=>{
    if(event.target?.id!=="messageInput")return;
    updateVisibleViewport();
    setTimeout(updateVisibleViewport,80);
    setTimeout(updateVisibleViewport,220);
  });
  document.addEventListener("focusout",event=>{
    if(event.target?.id!=="messageInput")return;
    setTimeout(updateVisibleViewport,80);
  });
  updateVisibleViewport();
})();


// AMORA CONVERSATION STARTERS — suggestions never send automatically.
function renderAmoraConversationStarters() {
  const panel = document.getElementById("amoraConversationStarters");
  const input = document.getElementById("messageInput");
  if (!panel || !input) return;
  panel.hidden = input.value.trim().length > 0;
}
document.getElementById("amoraConversationStarters")?.addEventListener("click", event => {
  const button = event.target.closest("[data-amora-starter]");
  if (!button) return;
  const input = document.getElementById("messageInput");
  if (!input || !activeConversationId) return;
  input.value = button.dataset.amoraStarter || "";
  input.dispatchEvent(new Event("input", { bubbles: true }));
  renderAmoraConversationStarters();
  input.focus();
});
document.getElementById("messageInput")?.addEventListener("input", renderAmoraConversationStarters);


async function renderOwnProfileGallery(userId) {
  const host = document.getElementById("profileGalleryPreview");
  if (!host || !supabase) return;
  const { data, error } = await supabase.from("member_profile_gallery").select("id, public_url, caption, position").eq("user_id", userId).order("position", { ascending: true });
  if (error) { host.textContent = "Your saved gallery appears after database setup."; return; }
  host.replaceChildren();
  (data || []).forEach(photo => {
    const figure = document.createElement("figure"), img = document.createElement("img"), caption = document.createElement("figcaption");
    img.src = photo.public_url; img.alt = photo.caption || "Profile photo"; img.loading = "lazy";
    caption.textContent = photo.caption || " "; figure.append(img, caption); host.append(figure);
  });
  if (!data?.length) host.textContent = "No extra photos added yet.";
}
async function enhanceAmoraGalleryPhoto(file) {
  if(!window.createImageBitmap)throw new Error("Photo enhancement is not supported in this browser. Turn it off to upload the original.");
  const bitmap=await createImageBitmap(file);
  const scale=Math.min(1,2048/Math.max(bitmap.width,bitmap.height));
  const canvas=document.createElement("canvas");
  canvas.width=Math.max(1,Math.round(bitmap.width*scale));
  canvas.height=Math.max(1,Math.round(bitmap.height*scale));
  const context=canvas.getContext("2d");
  if(!context){bitmap.close?.();throw new Error("Could not prepare the photo for enhancement.");}
  context.fillStyle="#ffffff";
  context.fillRect(0,0,canvas.width,canvas.height);
  context.filter="brightness(1.05) contrast(1.08) saturate(1.07)";
  context.drawImage(bitmap,0,0,canvas.width,canvas.height);
  bitmap.close?.();
  const blob=await new Promise(resolve=>canvas.toBlob(resolve,"image/jpeg",0.9));
  if(!blob)throw new Error("Photo enhancement could not create an image.");
  const baseName=file.name.replace(/\\.[^.]+$/,"");
  const enhanced=new File([blob],baseName+"-enhanced.jpg",{type:"image/jpeg",lastModified:Date.now()});
  if(enhanced.size>10*1024*1024)throw new Error("The enhanced photo is over 10 MB. Choose a smaller original or turn enhancement off.");
  return enhanced;
}

async function saveAmoraProfileMedia(userId) {
  const input = document.getElementById("profileGalleryPhotos"), voiceInput = document.getElementById("profileVoiceIntro");
  const sourceFiles = [...(input?.files || [])];
  const enhancePhotos = document.getElementById("amoraAutoEnhanceGallery")?.checked === true;
  const files = [];
  const { count, error: countError } = await supabase.from("member_profile_gallery").select("id", {count:"exact",head:true}).eq("user_id",userId);
  if (countError) throw new Error("Gallery database setup is not ready. Your profile details were saved.");
  if ((count || 0) + sourceFiles.length > 12) throw new Error("Your profile can contain up to 12 extra gallery photos.");
  const captions = (document.getElementById("profileGalleryCaptions").value || "").split("|").map(x=>x.trim());
  for (const [i,sourceFile] of sourceFiles.entries()) {
    if (!["image/jpeg","image/png","image/webp"].includes(sourceFile.type) || sourceFile.size > 10*1024*1024) throw new Error("Gallery photos must be JPG, PNG or WEBP under 10 MB each.");
    const file = enhancePhotos ? await enhanceAmoraGalleryPhoto(sourceFile) : sourceFile;
    files.push(file);
    const path = userId+"/gallery-"+Date.now()+"-"+i+"."+file.type.split("/")[1];
    const {error:upErr}=await supabase.storage.from("profile-media").upload(path,file,{contentType:file.type,upsert:false});
    if(upErr) throw upErr;
    const {data:urlData}=supabase.storage.from("profile-media").getPublicUrl(path);
    const {error:rowErr}=await supabase.from("member_profile_gallery").insert({user_id:userId,storage_path:path,public_url:urlData.publicUrl,caption:(captions[i]||"").slice(0,120),position:(count||0)+i});
    if(rowErr) {
      await supabase.storage.from("profile-media").remove([path]);
      throw rowErr;
    }
  }
  if(files.length){input.value="";await renderOwnProfileGallery(userId);}
  const voice=voiceInput?.files?.[0];
  if(voice){
    if(!["audio/webm","audio/ogg","audio/mpeg","audio/mp4"].includes(voice.type)||voice.size>10*1024*1024) throw new Error("Voice intro must be WEBM, OGG, MP3 or M4A under 5 MB.");
    const {data:old}=await supabase.from("member_match_profiles").select("voice_intro_path").eq("user_id",userId).maybeSingle();
    const ext=voice.type==="audio/mpeg"?"mp3":voice.type==="audio/mp4"?"m4a":voice.type.split("/")[1];
    const path=userId+"/voice-intro-"+Date.now()+"."+ext;
    const {error:upErr}=await supabase.storage.from("profile-media").upload(path,voice,{contentType:voice.type,upsert:false});
    if(upErr) throw upErr;
    const {error:saveErr}=await supabase.from("member_profile_public_details").update({voice_intro_path:path}).eq("user_id",userId);
    if(saveErr) throw saveErr;
    if(old?.voice_intro_path) await supabase.storage.from("profile-media").remove([old.voice_intro_path]);
    voiceInput.value="";
  }
}


document.getElementById("profileVoiceIntro")?.addEventListener("change", async event => {
  const file = event.target.files?.[0];
  if (!file) return;
  if (!["audio/webm","audio/ogg","audio/mpeg","audio/mp4"].includes(file.type) || file.size > 5*1024*1024) {
    event.target.value = ""; showToast("Choose WEBM, OGG, MP3 or M4A audio under 5 MB."); return;
  }
  const objectUrl = URL.createObjectURL(file);
  const audio = new Audio();
  audio.preload = "metadata";
  audio.src = objectUrl;
  audio.onloadedmetadata = () => {
    URL.revokeObjectURL(objectUrl);
    if (!Number.isFinite(audio.duration) || audio.duration > 30) {
      event.target.value = ""; showToast("Your voice introduction must be 30 seconds or shorter.");
    }
  };
  audio.onerror = () => { URL.revokeObjectURL(objectUrl); };
});


// BLOCKED MEMBERS — review and undo your own blocks.
async function loadAmoraBlockedMembers() {
  const list = document.getElementById("amoraBlockedMembersList");
  const status = document.getElementById("amoraBlockedMembersStatus");
  if (!list || !status) return;
  list.replaceChildren();
  status.textContent = "Loading blocked members…";
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please sign in to manage blocked members.");
    const { data: blocks, error } = await supabase.from("user_blocks")
      .select("blocked_user_id, created_at").eq("blocker_id", user.id)
      .order("created_at", { ascending: false });
    if (error) throw error;
    if (!blocks?.length) {
      status.textContent = "You have not blocked any members.";
      return;
    }
    const ids = blocks.map(item => item.blocked_user_id);
    const { data: profiles, error: profileError } = await supabase.from("profiles")
      .select("id, username, display_name, avatar_url").in("id", ids);
    if (profileError) throw profileError;
    const byId = new Map((profiles || []).map(profile => [profile.id, profile]));
    for (const block of blocks) {
      const profile = byId.get(block.blocked_user_id);
      const row = document.createElement("div");
      row.className = "amora-blocked-member";
      const identity = document.createElement("div");
      identity.className = "amora-blocked-identity";
      const avatar = document.createElement("span");
      avatar.className = "amora-blocked-avatar";
      if (profile?.avatar_url) {
        const image = document.createElement("img");
        image.src = profile.avatar_url;
        image.alt = "";
        image.loading = "lazy";
        avatar.append(image);
      } else {
        avatar.textContent = ((profile?.display_name || profile?.username || "A").trim()[0] || "A").toUpperCase();
      }
      const name = document.createElement("strong");
      name.textContent = profile?.display_name || (profile?.username ? "@" + profile.username : "Amora member");
      identity.append(avatar, name);
      const unblock = document.createElement("button");
      unblock.type = "button";
      unblock.className = "btn secondary";
      unblock.textContent = "Unblock";
      unblock.addEventListener("click", async () => {
        if (!confirm("Unblock this member? They may be able to find or contact you again if other settings allow it.")) return;
        unblock.disabled = true;
        try {
          const { error: deleteError } = await supabase.from("user_blocks").delete()
            .eq("blocker_id", user.id).eq("blocked_user_id", block.blocked_user_id);
          if (deleteError) throw deleteError;
          row.remove();
          if (!list.children.length) status.textContent = "You have not blocked any members.";
          showToast("Member unblocked.");
        } catch (deleteError) {
          showToast(deleteError.message || "Could not unblock this member.");
          unblock.disabled = false;
        }
      });
      row.append(identity, unblock);
      list.append(row);
    }
    status.textContent = blocks.length + (blocks.length === 1 ? " blocked member" : " blocked members");
  } catch (error) {
    status.textContent = "Blocked members could not be loaded.";
    showToast(error.message || "Could not load blocked members.");
  }
}
document.getElementById("refreshAmoraBlockedMembers")?.addEventListener("click", () => loadAmoraBlockedMembers());

// AMORA SAFETY TOOLS — private emergency contact and date-plan check-ins.
let amoraActiveDatePlan = null;
async function loadAmoraSafetyTools() {
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return;
  const { data: contact, error: contactError } = await supabase.from("member_safety_settings")
    .select("emergency_contact_name, emergency_contact_phone").eq("user_id", user.id).maybeSingle();
  if (contactError) console.warn("Safety contact settings are awaiting database setup:", contactError.message);
  if (contact) {
    document.getElementById("amoraEmergencyName").value = contact.emergency_contact_name || "";
    document.getElementById("amoraEmergencyPhone").value = contact.emergency_contact_phone || "";
    document.getElementById("amoraEmergencyStatus").textContent = "Trusted contact saved privately.";
  }
  const { data: plan, error: planError } = await supabase.from("member_date_plans")
    .select("id, person_name, venue, starts_at, checkin_due_at, status, checked_in_at")
    .eq("user_id", user.id).eq("status", "active").order("created_at", {ascending:false}).limit(1).maybeSingle();
  if (planError) console.warn("Date safety plans are awaiting database setup:", planError.message);
  if (plan) showAmoraActiveDatePlan(plan, contact);
  else {
    amoraActiveDatePlan = null;
    const panel = document.getElementById("amoraActiveDatePlan");
    if (panel) panel.hidden = true;
  }
}
function showAmoraActiveDatePlan(plan, contact = null) {
  amoraActiveDatePlan = plan;
  const panel = document.getElementById("amoraActiveDatePlan");
  if (!panel) return;
  panel.hidden = false;
  document.getElementById("amoraActiveDateSummary").textContent =
    (plan.person_name ? "Meeting " + plan.person_name + " · " : "") + plan.venue +
    " · " + new Date(plan.starts_at).toLocaleString() +
    " · Check-in by " + new Date(plan.checkin_due_at).toLocaleString();
  const overdue = new Date(plan.checkin_due_at).getTime() <= Date.now();
  const alert = document.getElementById("amoraOverdueDateAlert");
  if (alert) alert.hidden = !overdue;
  const safePhone = /^\+[1-9]\d{7,14}$/.test(contact?.emergency_contact_phone || "");
  const callLink = document.getElementById("amoraCallTrustedContact");
  const textLink = document.getElementById("amoraTextTrustedContact");
  if (callLink) {
    callLink.hidden = !overdue || !safePhone;
    callLink.href = safePhone ? "tel:" + contact.emergency_contact_phone : "#";
  }
  if (textLink) {
    textLink.hidden = !overdue || !safePhone;
    const message = "My Amora date check-in is overdue. Please check on me.";
    textLink.href = safePhone ? "sms:" + contact.emergency_contact_phone + "?body=" + encodeURIComponent(message) : "#";
  }
}
function amoraDateShareText(plan, contactName, contactPhone) {
  return "My Amora date plan\n" +
    (plan.person_name ? "Meeting: " + plan.person_name + "\n" : "") +
    "Place: " + plan.venue + "\n" +
    "Date and time: " + new Date(plan.starts_at).toLocaleString() + "\n" +
    "Check-in time: " + new Date(plan.checkin_due_at).toLocaleString() + "\n" +
    (contactName ? "Trusted contact: " + contactName + (contactPhone ? " (" + contactPhone + ")" : "") + "\n" : "") +
    "I will let you know when I am safe. If you cannot reach me after the check-in time, please contact me.";
}
async function shareAmoraDatePlan(plan) {
  const { data: { user } } = await supabase.auth.getUser();
  const { data: contact } = await supabase.from("member_safety_settings")
    .select("emergency_contact_name, emergency_contact_phone").eq("user_id", user.id).maybeSingle();
  const text = amoraDateShareText(plan, contact?.emergency_contact_name, contact?.emergency_contact_phone);
  if (navigator.share) {
    try { await navigator.share({title:"My Amora date plan", text}); }
    catch (error) { if (error.name !== "AbortError") throw error; }
  } else if (navigator.clipboard?.writeText) {
    await navigator.clipboard.writeText(text);
    showToast("Date plan copied. Paste it into a message to your trusted contact.");
  } else {
    throw new Error("Sharing is not supported on this device. Please copy your date details manually.");
  }
}
document.getElementById("amoraEmergencyContactForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const button = event.currentTarget.querySelector('button[type="submit"]');
  button.disabled = true;
  try {
    const {data:{user}} = await supabase.auth.getUser();
    if (!user) throw new Error("Please sign in first.");
    const name = document.getElementById("amoraEmergencyName").value.trim();
    const phone = document.getElementById("amoraEmergencyPhone").value.trim();
    if (!name || !/^\+[1-9]\d{7,14}$/.test(phone)) throw new Error("Enter a contact name and phone in international format, e.g. +254712345678.");
    const {error} = await supabase.from("member_safety_settings").upsert({
      user_id:user.id, emergency_contact_name:name, emergency_contact_phone:phone, updated_at:new Date().toISOString()
    },{onConflict:"user_id"});
    if (error) throw error;
    document.getElementById("amoraEmergencyStatus").textContent = "Trusted contact saved privately.";
    showToast("Trusted emergency contact saved.");
  } catch(error) { showToast(error.message || "Could not save trusted contact."); }
  finally { button.disabled = false; }
});
document.getElementById("amoraShareDateForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = event.currentTarget, button = form.querySelector('button[type="submit"]');
  button.disabled = true;
  try {
    const {data:{user}} = await supabase.auth.getUser();
    if (!user) throw new Error("Please sign in first.");
    const venue = document.getElementById("amoraDateVenue").value.trim();
    const person = document.getElementById("amoraDatePerson").value.trim();
    const startsAt = new Date(document.getElementById("amoraDateStart").value);
    const checkinAt = new Date(document.getElementById("amoraDateCheckin").value);
    if (!venue || !Number.isFinite(startsAt.getTime()) || !Number.isFinite(checkinAt.getTime())) throw new Error("Complete the venue, date and check-in time.");
    if (startsAt <= new Date() || checkinAt <= startsAt) throw new Error("Choose a future date and a check-in time after the date starts.");
    const {error} = await supabase.from("member_date_plans").update({status:"closed"}).eq("user_id",user.id).eq("status","active");
    if (error) throw error;
    const payload = {user_id:user.id, person_name:person || null, venue, starts_at:startsAt.toISOString(), checkin_due_at:checkinAt.toISOString()};
    const {data:plan,error:insertError} = await supabase.from("member_date_plans").insert(payload).select("id, person_name, venue, starts_at, checkin_due_at, status").single();
    if (insertError) throw insertError;
    showAmoraActiveDatePlan(plan);
    document.getElementById("amoraDateStatus").textContent = "Date plan saved. Choose a trusted person in the share sheet.";
    await shareAmoraDatePlan(plan);
    showToast("Your date plan is ready to share.");
  } catch(error) { showToast(error.message || "Could not create date plan."); }
  finally { button.disabled = false; }
});
document.getElementById("amoraReshareDate")?.addEventListener("click", async () => {
  if (!amoraActiveDatePlan) return;
  try { await shareAmoraDatePlan(amoraActiveDatePlan); }
  catch(error) { showToast(error.message || "Could not share date plan."); }
});
document.getElementById("amoraDateSafeCheckin")?.addEventListener("click", async () => {
  if (!amoraActiveDatePlan) return;
  const button = document.getElementById("amoraDateSafeCheckin");
  button.disabled = true;
  try {
    const {error} = await supabase.from("member_date_plans").update({status:"checked_in", checked_in_at:new Date().toISOString()})
      .eq("id",amoraActiveDatePlan.id).eq("status","active");
    if (error) throw error;
    amoraActiveDatePlan = null;
    document.getElementById("amoraActiveDatePlan").hidden = true;
    document.getElementById("amoraDateStatus").textContent = "Your safe check-in is recorded.";
    showToast("Glad you're safe. Check-in recorded.");
  } catch(error) { showToast(error.message || "Could not record check-in."); }
  finally { button.disabled = false; }
});

/* AMORA DOUBLE DATE & GROUP DATING */
async function loadAmoraGroupDates() {
  const matchList = document.getElementById("groupDateMatchesList");
  const matchStatus = document.getElementById("groupDateMatchesStatus");
  const datesList = document.getElementById("groupDatesList");
  if (!matchList || !datesList || !supabase) return;
  const { data: { user }, error: userError } = await supabase.auth.getUser();
  if (userError || !user) {
    matchStatus.textContent = "Log in to plan a group date.";
    datesList.textContent = "Log in to view your invitations.";
    return;
  }
  matchList.replaceChildren();
  matchStatus.textContent = "Loading your matches…";
  try {
    const { data: matches, error } = await supabase.from("matches")
      .select("id,user_a,user_b")
      .or("user_a.eq." + user.id + ",user_b.eq." + user.id);
    if (error) throw error;
    const otherIds = [];
    for (const match of matches || []) {
      const otherId = match.user_a === user.id ? match.user_b : match.user_a;
      const { data: blocked, error: blockError } = await supabase.rpc("are_users_blocked", { user_one: user.id, user_two: otherId });
      if (blockError) throw blockError;
      if (!blocked) otherIds.push(otherId);
    }
    const uniqueIds = [...new Set(otherIds)];
    const { data: profiles, error: profileError } = uniqueIds.length
      ? await supabase.from("profiles").select("id,display_name,username,avatar_url").in("id", uniqueIds)
      : { data: [], error: null };
    if (profileError) throw profileError;
    for (const profile of profiles || []) {
      const label = document.createElement("label");
      label.className = "group-date-invitee";
      const checkbox = document.createElement("input");
      checkbox.type = "checkbox";
      checkbox.name = "groupDateInvitee";
      checkbox.value = profile.id;
      const name = document.createElement("span");
      name.textContent = profile.display_name || (profile.username ? "@" + profile.username : "Amora member");
      label.append(checkbox, name);
      matchList.append(label);
    }
    matchStatus.textContent = profiles?.length
      ? "Choose 1–5 people. Your invitations are private."
      : "You need an existing match before you can invite someone.";
    await renderAmoraGroupDates(user);
  } catch (error) {
    console.error("Group date matches error:", error);
    matchStatus.textContent = error.message || "Could not load your matches.";
    datesList.textContent = "Could not load group dates.";
  }
}

async function renderAmoraGroupDates(user) {
  const list = document.getElementById("groupDatesList");
  if (!list) return;
  list.replaceChildren();
  const { data: memberships, error } = await supabase.from("amora_group_date_members")
    .select("group_date_id,status")
    .eq("user_id", user.id);
  if (error) throw error;
  const ids = [...new Set((memberships || []).map(item => item.group_date_id))];
  if (!ids.length) {
    list.textContent = "No group dates yet. Create one or wait for an invitation.";
    return;
  }
  const { data: dates, error: datesError } = await supabase.from("amora_group_dates")
    .select("id,host_user_id,title,venue,starts_at,description,status,created_at")
    .in("id", ids).order("starts_at", { ascending: true });
  if (datesError) throw datesError;
  const profileIds = [...new Set((dates || []).map(item => item.host_user_id))];
  const { data: hosts, error: hostsError } = await supabase.from("profiles")
    .select("id,display_name,username").in("id", profileIds);
  if (hostsError) throw hostsError;
  const hostMap = new Map((hosts || []).map(item => [item.id, item]));
  for (const date of dates || []) {
    const membership = memberships.find(item => item.group_date_id === date.id);
    const card = document.createElement("article");
    card.className = "group-date-card";
    const title = document.createElement("h3"); title.textContent = date.title;
    const venue = document.createElement("p"); venue.textContent = "📍 " + date.venue;
    const when = document.createElement("p"); when.textContent = "🗓 " + new Date(date.starts_at).toLocaleString();
    const host = hostMap.get(date.host_user_id);
    const by = document.createElement("p"); by.className = "fine";
    by.textContent = "Organised by " + (host?.display_name || host?.username || "Amora member");
    const status = document.createElement("span"); status.className = "group-date-status"; status.textContent = date.status === "cancelled" ? "Cancelled" : membership.status[0].toUpperCase() + membership.status.slice(1);
    card.append(title, venue, when, by, status);
    const { data: roster, error: rosterError } = await supabase.rpc("get_amora_group_date_roster", { p_group_date_id: date.id });
    if (rosterError) throw rosterError;
    const acceptedCount = (roster || []).filter(person => person.status === "accepted").length;
    const invitedCount = (roster || []).filter(person => person.status === "invited").length;
    const declinedCount = (roster || []).filter(person => person.status === "declined").length;
    const attendance = document.createElement("p");
    attendance.className = "fine";
    attendance.textContent = acceptedCount + " accepted · " + invitedCount + " awaiting · " + declinedCount + " declined";
    card.append(attendance);
    if (date.description) { const details = document.createElement("p"); details.textContent = date.description; card.append(details); }
    if (date.status === "planned" && membership.status === "invited" && new Date(date.starts_at) > new Date()) {
      for (const [value,labelText] of [["accepted","Accept invitation"],["declined","Decline"]]) {
        const button = document.createElement("button"); button.type = "button"; button.className = "btn " + (value === "accepted" ? "primary" : "secondary"); button.textContent = labelText;
        button.addEventListener("click", async () => {
          button.disabled = true;
          const { error: responseError } = await supabase.rpc("respond_amora_group_date", { p_group_date_id: date.id, p_response: value });
          if (responseError) { showToast(responseError.message || "Could not update invitation."); button.disabled = false; return; }
          showToast(value === "accepted" ? "You're in! Invitation accepted." : "Invitation declined.");
          await renderAmoraGroupDates(user);
        });
        card.append(button);
      }
    }
    if (date.status === "planned" && date.host_user_id === user.id) {
      const cancel = document.createElement("button"); cancel.type = "button"; cancel.className = "btn secondary"; cancel.textContent = "Cancel group date";
      cancel.addEventListener("click", async () => {
        if (!confirm("Cancel this group date and notify invitees in their invitation list?")) return;
        cancel.disabled = true;
        const { error: cancelError } = await supabase.rpc("cancel_amora_group_date", { p_group_date_id: date.id });
        if (cancelError) { showToast(cancelError.message || "Could not cancel group date."); cancel.disabled = false; return; }
        showToast("Group date cancelled.");
        await renderAmoraGroupDates(user);
      });
      card.append(cancel);
    }
    list.append(card);
  }
}

const groupDateForm = document.getElementById("groupDateForm");
groupDateForm?.addEventListener("submit", async event => {
  event.preventDefault();
  const button = document.getElementById("createGroupDateButton");
  const invitees = [...document.querySelectorAll('input[name="groupDateInvitee"]:checked')].map(item => item.value);
  if (invitees.length < 1 || invitees.length > 5) { showToast("Choose between 1 and 5 matched members."); return; }
  const startsAt = new Date(document.getElementById("groupDateStartsAt").value);
  if (Number.isNaN(startsAt.getTime()) || startsAt <= new Date()) { showToast("Choose a date and time in the future."); return; }
  button.disabled = true; button.textContent = "Creating…";
  try {
    const { data, error } = await supabase.rpc("create_amora_group_date", {
      p_title: document.getElementById("groupDateTitle").value.trim(),
      p_venue: document.getElementById("groupDateVenue").value.trim(),
      p_starts_at: startsAt.toISOString(),
      p_description: document.getElementById("groupDateDescription").value.trim(),
      p_invitee_ids: invitees
    });
    if (error) throw error;
    groupDateForm.reset();
    showToast("Group date invitations sent!");
    const { data: { user } } = await supabase.auth.getUser();
    await loadAmoraGroupDates();
  } catch (error) {
    console.error("Create group date error:", error);
    showToast(error.message || "Could not create group date.");
  } finally {
    button.disabled = false; button.textContent = "Create invitations";
  }
});
document.getElementById("refreshGroupDates")?.addEventListener("click", loadAmoraGroupDates);

/* AMORA INTEREST COMMUNITIES */
let activeAmoraCommunity = null;
let activeAmoraCommunityJoined = false;

async function loadAmoraCommunities(searchTerm = "") {
  const grid = document.getElementById("amoraCommunitiesGrid");
  if (!grid || !supabase) return;
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) { grid.textContent = "Log in to explore communities."; return; }
  grid.replaceChildren();
  const { data: communities, error } = await supabase.from("amora_communities")
    .select("id,name,slug,topic,description,created_by,created_at")
    .eq("is_active", true).order("name", { ascending: true });
  if (error) throw error;
  const { data: memberships, error: membershipError } = await supabase.from("amora_community_members")
    .select("community_id").eq("user_id", user.id);
  if (membershipError) throw membershipError;
  const joinedIds = new Set((memberships || []).map(item => item.community_id));
  const filtered = (communities || []).filter(item => {
    const text = (item.name + " " + item.topic + " " + item.description).toLowerCase();
    return text.includes(searchTerm.trim().toLowerCase());
  });
  if (!filtered.length) { grid.textContent = "No communities found. Try another search or create one."; return; }
  const counts = await supabase.rpc("get_amora_community_member_counts", { p_community_ids: filtered.map(item => item.id) });
  if (counts.error) throw counts.error;
  const countMap = new Map((counts.data || []).map(item => [item.community_id, item.member_count]));
  const icons = {"Music":"🎵","Movies & Anime":"🎬","Food & Cooking":"🍜","Travel":"✈️","Fitness & Wellness":"💪","Books & Learning":"📚","Gaming":"🎮","Photography & Art":"🎨","Faith & Values":"🤝","Other":"💬"};
  for (const community of filtered) {
    const card = document.createElement("article"); card.className = "amora-community-card"; card.dataset.communityId = community.id;
    const icon = document.createElement("div"); icon.className = "community-topic-icon"; icon.textContent = icons[community.topic] || "♡";
    const title = document.createElement("h3"); title.textContent = community.name;
    const topic = document.createElement("span"); topic.className = "community-topic-tag"; topic.textContent = community.topic;
    const desc = document.createElement("p"); desc.textContent = community.description;
    const meta = document.createElement("small"); meta.textContent = (countMap.get(community.id) || 0) + " members";
    const open = document.createElement("button"); open.type = "button"; open.className = "btn " + (joinedIds.has(community.id) ? "primary" : "secondary"); open.textContent = joinedIds.has(community.id) ? "Open community" : "View community";
    open.addEventListener("click", () => openAmoraCommunity(community, joinedIds.has(community.id)));
    card.append(icon, topic, title, desc, meta, open); grid.append(card);
  }
}

async function openAmoraCommunity(community, joined) {
  activeAmoraCommunity = community;
  activeAmoraCommunityJoined = joined;
  document.getElementById("amoraCommunitiesGrid").hidden = true;
  document.querySelector(".communities-create-panel").hidden = true;
  document.querySelector(".communities-toolbar").hidden = true;
  const detail = document.getElementById("amoraCommunityDetail"); detail.hidden = false;
  document.getElementById("amoraCommunityDetailName").textContent = community.name;
  document.getElementById("amoraCommunityDetailDescription").textContent = community.description + " · " + community.topic;
  const memberButton = document.getElementById("amoraCommunityMembershipButton");
  memberButton.textContent = joined ? "Leave community" : "Join community";
  memberButton.className = "btn " + (joined ? "secondary" : "primary");
  document.getElementById("amoraCommunityPostComposer").hidden = !joined;
  memberButton.onclick = async () => {
    memberButton.disabled = true;
    const { error } = await supabase.rpc(joined ? "leave_amora_community" : "join_amora_community", { p_community_id: community.id });
    if (error) { showToast(error.message || "Could not update membership."); memberButton.disabled = false; return; }
    showToast(joined ? "You left the community." : "Welcome to the community!");
    await openAmoraCommunity(community, !joined);
    await loadAmoraCommunities(document.getElementById("amoraCommunitySearch").value);
  };
  await loadAmoraCommunityPosts(community.id, joined);
}

async function loadAmoraCommunityPosts(communityId, joined) {
  const list = document.getElementById("amoraCommunityPosts"); list.replaceChildren();
  if (!joined) { list.textContent = "Join this community to read and share its posts."; return; }
  const { data: posts, error } = await supabase.from("amora_community_posts")
    .select("id,community_id,user_id,body,created_at")
    .eq("community_id", communityId).order("created_at", { ascending: false }).limit(50);
  if (error) throw error;
  const ids = [...new Set((posts || []).map(post => post.user_id))];
  const { data: profiles, error: profileError } = ids.length
    ? await supabase.from("profiles").select("id,display_name,username,avatar_url").in("id", ids)
    : { data: [], error: null };
  if (profileError) throw profileError;
  const profileMap = new Map((profiles || []).map(profile => [profile.id, profile]));
  if (!posts?.length) { list.textContent = "No posts yet. Start the conversation with a friendly introduction."; return; }
  for (const post of posts) {
    const card = document.createElement("article"); card.className = "community-post-card";
    const profile = profileMap.get(post.user_id);
    const author = document.createElement("strong"); author.textContent = profile?.display_name || profile?.username || "Amora member";
    const date = document.createElement("small"); date.textContent = new Date(post.created_at).toLocaleString();
    const body = document.createElement("p"); body.textContent = post.body;
    card.append(author, date, body); list.append(card);
  }
}

document.getElementById("amoraBackToCommunities")?.addEventListener("click", () => {
  document.getElementById("amoraCommunityDetail").hidden = true;
  document.getElementById("amoraCommunitiesGrid").hidden = false;
  document.querySelector(".communities-create-panel").hidden = false;
  document.querySelector(".communities-toolbar").hidden = false;
});
document.getElementById("amoraCommunitySearch")?.addEventListener("input", event => {
  loadAmoraCommunities(event.target.value).catch(error => console.warn("Community search failed:", error));
});
document.getElementById("amoraCommunityCreateForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const button = document.getElementById("amoraCreateCommunityButton"); button.disabled = true;
  try {
    const { data, error } = await supabase.rpc("create_amora_community", {
      p_name: document.getElementById("amoraCommunityName").value.trim(),
      p_topic: document.getElementById("amoraCommunityTopic").value,
      p_description: document.getElementById("amoraCommunityDescription").value.trim()
    });
    if (error) throw error;
    event.currentTarget.reset();
    showToast("Your community has been created!");
    await loadAmoraCommunities();
    const { data: community, error: getError } = await supabase.from("amora_communities").select("id,name,slug,topic,description,created_by,created_at").eq("id", data).single();
    if (getError) throw getError;
    await openAmoraCommunity(community, true);
  } catch (error) { showToast(error.message || "Could not create community."); }
  finally { button.disabled = false; }
});
document.getElementById("amoraCommunityPostForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!activeAmoraCommunity || !activeAmoraCommunityJoined) return;
  const button = document.getElementById("amoraCommunityPostButton"); button.disabled = true;
  try {
    const { error } = await supabase.rpc("create_amora_community_post", {
      p_community_id: activeAmoraCommunity.id,
      p_body: document.getElementById("amoraCommunityPostText").value.trim()
    });
    if (error) throw error;
    event.currentTarget.reset(); showToast("Your post was shared.");
    await loadAmoraCommunityPosts(activeAmoraCommunity.id, true);
  } catch (error) { showToast(error.message || "Could not share your post."); }
  finally { button.disabled = false; }
});


/* AMORA MUSIC DISCOVERY */
async function loadAmoraMusicDiscovery() {
  const feed = document.getElementById("amoraMusicFeed");
  const matches = document.getElementById("amoraMusicMatches");
  if (!feed || !matches || !supabase) return;
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) { feed.textContent = "Log in to discover music."; matches.replaceChildren(); return; }
  feed.textContent = "Loading songs…"; matches.textContent = "Finding shared music tastes…";
  const [{ data: shares, error: shareError }, { data: details, error: detailsError }, { data: ownDetails }] = await Promise.all([
    supabase.from("amora_music_shares").select("id,user_id,title,artist,music_url,note,created_at").order("created_at",{ascending:false}).limit(60),
    supabase.from("member_profile_public_details").select("user_id,favorite_music").not("favorite_music","is",null).neq("favorite_music",""),
    supabase.from("member_profile_public_details").select("favorite_music").eq("user_id",user.id).maybeSingle()
  ]);
  if (shareError) throw shareError;
  if (detailsError) console.warn("Music taste matching unavailable until profile migrations are ready:",detailsError.message);
  const ids=[...new Set((shares||[]).map(item=>item.user_id).concat((details||[]).map(item=>item.user_id)))];
  const {data:profiles,error:profileError}=ids.length?await supabase.from("profiles").select("id,display_name,username,avatar_url").in("id",ids).eq("is_discoverable",true).in("visibility",["public","members"]):{data:[],error:null};
  if(profileError) throw profileError;
  const profileMap=new Map((profiles||[]).map(p=>[p.id,p]));
  feed.replaceChildren();
  for(const item of shares||[]){
    const person=profileMap.get(item.user_id); if(!person) continue;
    const card=document.createElement("article"); card.className="amora-music-card"; card.dataset.musicShareId=item.id;
    const title=document.createElement("h3"); title.textContent=item.title;
    const artist=document.createElement("p"); artist.className="music-artist"; artist.textContent="by "+item.artist;
    const author=document.createElement("small"); author.textContent="Shared by "+(person.display_name||person.username||"Amora member");
    card.append(title,artist,author);
    if(item.note){const note=document.createElement("p");note.textContent=item.note;card.append(note);}
    if(item.music_url){const link=document.createElement("a");link.href=item.music_url;link.target="_blank";link.rel="noopener noreferrer";link.textContent="Open song ↗";card.append(link);}
    if(item.user_id===user.id){const remove=document.createElement("button");remove.type="button";remove.className="btn secondary";remove.textContent="Delete";remove.addEventListener("click",async()=>{if(!confirm("Delete this song share?"))return;remove.disabled=true;const {error}=await supabase.rpc("delete_amora_music_share",{p_share_id:item.id});if(error){showToast(error.message||"Could not delete song.");remove.disabled=false;return;}showToast("Song share deleted.");await loadAmoraMusicDiscovery();});card.append(remove);}
    feed.append(card);
  }
  if(!feed.children.length) feed.textContent="No songs shared yet. Be the first to add one!";
  matches.replaceChildren();
  const mine=(ownDetails?.favorite_music||"").toLowerCase().split(/[,;|]/).map(v=>v.trim()).filter(v=>v.length>1);
  const ranked=(details||[]).filter(row=>row.user_id!==user.id&&profileMap.has(row.user_id)).map(row=>{const theirs=(row.favorite_music||"").toLowerCase();const common=mine.filter(tag=>theirs.includes(tag)||tag.includes(theirs));return {row,common};}).filter(x=>x.common.length).sort((a,b)=>b.common.length-a.common.length).slice(0,12);
  for(const item of ranked){const person=profileMap.get(item.row.user_id);const card=document.createElement("article");card.className="amora-music-match-card";const name=document.createElement("strong");name.textContent=person.display_name||person.username||"Amora member";const taste=document.createElement("p");taste.textContent="Shared taste: "+item.common.join(", ");card.append(name,taste);matches.append(card);}
  if(!matches.children.length) matches.textContent=mine.length?"No similar music tastes found yet. Add artists or genres to your profile's Favourite music field.":"Add your favourite artists or genres to My Profile to find people with similar taste.";
}
document.getElementById("amoraMusicShareForm")?.addEventListener("submit",async event=>{
  event.preventDefault();const button=document.getElementById("amoraMusicShareButton");button.disabled=true;
  try{
    const rawUrl=document.getElementById("amoraMusicUrl").value.trim();let safeUrl=null;
    if(rawUrl){const parsed=new URL(rawUrl);if(parsed.protocol!=="https:")throw new Error("Music links must use HTTPS.");safeUrl=parsed.toString();}
    const {error}=await supabase.rpc("create_amora_music_share",{p_title:document.getElementById("amoraMusicTitle").value.trim(),p_artist:document.getElementById("amoraMusicArtist").value.trim(),p_music_url:safeUrl,p_note:document.getElementById("amoraMusicNote").value.trim()||null});
    if(error)throw error;event.currentTarget.reset();showToast("Your song was shared!");await loadAmoraMusicDiscovery();
  }catch(error){showToast(error.message||"Could not share this song.");}finally{button.disabled=false;}
});
document.getElementById("amoraMusicRefresh")?.addEventListener("click",()=>loadAmoraMusicDiscovery().catch(error=>showToast(error.message||"Could not refresh music.")));

/* AMORA EVENTS & GROUP MEETUPS */
async function loadAmoraEvents() {
  const list = document.getElementById("amoraEventsList");
  if (!list || !supabase) return;
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) { list.textContent = "Log in to explore events."; return; }
  list.replaceChildren();
  const { data: events, error } = await supabase.from("amora_events")
    .select("id,host_user_id,title,category,venue,starts_at,description,capacity,status,created_at")
    .eq("status", "planned").gt("starts_at", new Date().toISOString())
    .order("starts_at", { ascending: true }).limit(100);
  if (error) throw error;
  const { data: myRsvps, error: rsvpError } = await supabase.from("amora_event_rsvps")
    .select("event_id,status").eq("user_id", user.id);
  if (rsvpError) throw rsvpError;
  const rsvpMap = new Map((myRsvps || []).map(item => [item.event_id, item.status]));
  const { data: counts, error: countsError } = await supabase.rpc("get_amora_event_rsvp_counts", {
    p_event_ids: (events || []).map(item => item.id)
  });
  if (countsError) throw countsError;
  const countMap = new Map((counts || []).map(item => [item.event_id, Number(item.going_count)]));
  const { data: hosts, error: hostError } = events?.length
    ? await supabase.from("profiles").select("id,display_name,username").in("id", [...new Set(events.map(item => item.host_user_id))])
    : { data: [], error: null };
  if (hostError) throw hostError;
  const hostMap = new Map((hosts || []).map(item => [item.id, item]));
  const search = (document.getElementById("amoraEventSearch")?.value || "").trim().toLowerCase();
  const category = document.getElementById("amoraEventCategoryFilter")?.value || "";
  const filtered = (events || []).filter(item =>
    (!category || item.category === category) &&
    (!search || (item.title + " " + item.venue + " " + item.description + " " + item.category).toLowerCase().includes(search))
  );
  if (!filtered.length) { list.textContent = events?.length ? "No events match those filters." : "No upcoming events yet. Be the first to host one!"; return; }
  for (const event of filtered) {
    const card = document.createElement("article"); card.className = "amora-event-card"; card.dataset.eventId = event.id;
    const categoryTag = document.createElement("span"); categoryTag.className = "event-category-tag"; categoryTag.textContent = event.category;
    const title = document.createElement("h3"); title.textContent = event.title;
    const venue = document.createElement("p"); venue.textContent = "📍 " + event.venue;
    const when = document.createElement("p"); when.textContent = "🗓 " + new Date(event.starts_at).toLocaleString();
    const host = hostMap.get(event.host_user_id);
    const organiser = document.createElement("p"); organiser.className = "fine"; organiser.textContent = "Hosted by " + (host?.display_name || host?.username || "Amora member");
    const description = document.createElement("p"); description.textContent = event.description;
    const attendance = document.createElement("small"); attendance.className = "event-attendance";
    const going = countMap.get(event.id) || 0;
    attendance.textContent = going + " going" + (event.capacity ? " · " + Math.max(0,event.capacity-going) + " spaces left" : "");
    card.append(categoryTag,title,venue,when,organiser,description,attendance);
    const currentStatus = rsvpMap.get(event.id);
    if (event.host_user_id === user.id) {
      const own = document.createElement("span"); own.className = "event-host-label"; own.textContent = "You're hosting";
      card.append(own);
      const cancel = document.createElement("button"); cancel.type = "button"; cancel.className = "btn secondary"; cancel.textContent = "Cancel event";
      cancel.addEventListener("click", async () => {
        if (!confirm("Cancel this event? Members will no longer see it as upcoming.")) return;
        cancel.disabled = true;
        const { error: cancelError } = await supabase.rpc("cancel_amora_event", { p_event_id: event.id });
        if (cancelError) { showToast(cancelError.message || "Could not cancel event."); cancel.disabled = false; return; }
        showToast("Event cancelled."); await loadAmoraEvents();
      });
      card.append(cancel);
    } else {
      const rsvp = document.createElement("button"); rsvp.type = "button"; rsvp.className = "btn " + (currentStatus === "going" ? "secondary" : "primary");
      rsvp.textContent = currentStatus === "going" ? "Leave event" : currentStatus === "interested" ? "I'm interested · Join" : "I'm going";
      rsvp.addEventListener("click", async () => {
        rsvp.disabled = true;
        const rpc = currentStatus === "going" ? "leave_amora_event" : "rsvp_amora_event";
        const args = currentStatus === "going" ? { p_event_id: event.id } : { p_event_id: event.id };
        const { error: actionError } = await supabase.rpc(rpc, args);
        if (actionError) { showToast(actionError.message || "Could not update your RSVP."); rsvp.disabled = false; return; }
        showToast(currentStatus === "going" ? "You left the event." : "You're on the attendee list!");
        await loadAmoraEvents();
      });
      card.append(rsvp);
    }
    list.append(card);
  }
}

document.getElementById("amoraEventCreateForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const button = document.getElementById("amoraCreateEventButton"); button.disabled = true;
  const capacityValue = document.getElementById("amoraEventCapacity").value;
  const startsAt = new Date(document.getElementById("amoraEventStartsAt").value);
  if (Number.isNaN(startsAt.getTime()) || startsAt <= new Date()) {
    showToast("Choose a future date and time."); button.disabled = false; return;
  }
  try {
    const { error } = await supabase.rpc("create_amora_event", {
      p_title: document.getElementById("amoraEventTitle").value.trim(),
      p_category: document.getElementById("amoraEventCategory").value,
      p_venue: document.getElementById("amoraEventVenue").value.trim(),
      p_starts_at: startsAt.toISOString(),
      p_description: document.getElementById("amoraEventDescription").value.trim(),
      p_capacity: capacityValue ? Number(capacityValue) : null
    });
    if (error) throw error;
    event.currentTarget.reset(); showToast("Your event has been created!");
    await loadAmoraEvents();
  } catch (error) { showToast(error.message || "Could not create event."); }
  finally { button.disabled = false; }
});
document.getElementById("amoraEventSearch")?.addEventListener("input", () => loadAmoraEvents().catch(error => console.warn(error)));
document.getElementById("amoraEventCategoryFilter")?.addEventListener("change", () => loadAmoraEvents().catch(error => console.warn(error)));


// ACCOUNT SECURITY AND PRIVACY CONTROLS — authenticated Supabase operations.
async function loadAmoraMembershipManager() {
  const summary = document.getElementById("amoraMembershipSummary");
  const facts = document.getElementById("amoraMembershipFacts");
  const notice = document.getElementById("amoraMembershipNotice");
  const paymentsHost = document.getElementById("amoraMembershipPayments");
  if (!summary || !facts || !paymentsHost || !supabase) return;
  summary.textContent = "Loading your membership…";
  facts.replaceChildren();
  paymentsHost.textContent = "Loading payment history…";
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("Please sign in to view membership details.");
    const { data: subscriptions, error: subscriptionError } = await supabase
      .from("membership_subscriptions")
      .select("plan,status,current_period_start,current_period_end,created_at")
      .eq("user_id", user.id).order("created_at", { ascending: false }).limit(10);
    if (subscriptionError) throw subscriptionError;
    const now = Date.now();
    const active = (subscriptions || []).find(item =>
      item.status === "active" &&
      (!item.current_period_start || new Date(item.current_period_start).getTime() <= now) &&
      (!item.current_period_end || new Date(item.current_period_end).getTime() > now)
    );
    const plan = active?.plan || "free";
    const title = plan.charAt(0).toUpperCase() + plan.slice(1);
    summary.textContent = title + " membership";
    const addFact = (label, value) => {
      const item = document.createElement("div");
      item.className = "amora-membership-fact";
      const strong = document.createElement("strong");
      strong.textContent = label;
      const span = document.createElement("span");
      span.textContent = value;
      item.append(strong, span);
      facts.append(item);
    };
    addFact("Plan", title);
    addFact("Status", active ? "Active" : "Free / no active paid plan");
    if (active?.current_period_start) addFact("Period started", new Date(active.current_period_start).toLocaleDateString());
    if (active?.current_period_end) addFact("Current period ends", new Date(active.current_period_end).toLocaleDateString());
    if (notice) notice.textContent = active?.current_period_end
      ? "Your current paid period is scheduled to end on " + new Date(active.current_period_end).toLocaleDateString() + ". Renewal settings will be shown only when confirmed by the payment provider."
      : active ? "Your membership is active. A fixed period end is not recorded on this subscription."
      : "You are currently on Amora Free. Choose a paid plan whenever you're ready.";
    const { data: payments, error: paymentError } = await supabase
      .from("membership_payments").select("plan,status,reference")
      .eq("user_id", user.id).limit(10);
    if (paymentError) throw paymentError;
    paymentsHost.replaceChildren();
    if (!payments?.length) {
      const empty = document.createElement("p");
      empty.className = "fine";
      empty.textContent = "No membership payments recorded yet.";
      paymentsHost.append(empty);
    } else {
      payments.forEach(payment => {
        const row = document.createElement("div");
        row.className = "amora-payment-history-row";
        const detail = document.createElement("div");
        const planName = document.createElement("strong");
        planName.textContent = (payment.plan || "Membership").toString().toUpperCase();
        const reference = document.createElement("small");
        reference.textContent = payment.reference ? "Reference: " + payment.reference : "Payment reference unavailable";
        detail.append(planName, reference);
        const statusText = document.createElement("span");
        statusText.className = "amora-payment-status " + (payment.status === "successful" ? "is-success" : payment.status === "failed" ? "is-failed" : "");
        statusText.textContent = (payment.status || "pending").toString().replace(/_/g, " ");
        row.append(detail, statusText);
        paymentsHost.append(row);
      });
    }
  } catch (error) {
    summary.textContent = "Membership details unavailable";
    facts.textContent = error.message || "Could not load your membership.";
    paymentsHost.textContent = "Payment history could not be loaded. Please refresh or contact Amora support.";
    if (notice) notice.textContent = "If a payment has just completed, allow the payment confirmation process to finish before checking again.";
  }
}
document.getElementById("amoraRefreshMembership")?.addEventListener("click", () => loadAmoraMembershipManager());

async function loadAmoraSettingsVisibility() {
  const select = document.getElementById("amoraSettingsProfileVisibility");
  const incognito = document.getElementById("amoraSettingsIncognito");
  const status = document.getElementById("amoraSettingsVisibilityStatus");
  const button = document.getElementById("amoraSaveVisibility");
  if (!select || !incognito || !status || !button || !supabase) return;
  select.disabled = true;
  incognito.disabled = true;
  button.disabled = true;
  status.textContent = "Loading your privacy settings…";
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("Please sign in again.");
    const { data, error } = await supabase.from("profiles")
      .select("visibility, incognito_enabled").eq("id", user.id).maybeSingle();
    if (error) throw error;
    if (!data) throw new Error("Your profile privacy settings could not be found.");
    select.value = ["public", "members", "private"].includes(data.visibility) ? data.visibility : "members";
    incognito.checked = data.incognito_enabled === true;
    status.textContent = "Your saved privacy settings are loaded.";
    select.disabled = false;
    incognito.disabled = false;
    button.disabled = false;
  } catch (error) {
    status.textContent = error.message || "Could not load profile privacy settings.";
  }
}
document.getElementById("amoraSettingsVisibilityForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const select = document.getElementById("amoraSettingsProfileVisibility");
  const incognito = document.getElementById("amoraSettingsIncognito");
  const status = document.getElementById("amoraSettingsVisibilityStatus");
  const button = document.getElementById("amoraSaveVisibility");
  const visibility = select?.value;
  if (!["public", "members", "private"].includes(visibility)) {
    status.textContent = "Choose a valid profile visibility option.";
    return;
  }
  button.disabled = true;
  select.disabled = true;
  incognito.disabled = true;
  status.textContent = "Saving your privacy settings…";
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("Please sign in again.");
    const { data, error } = await supabase.from("profiles")
      .update({
        visibility,
        incognito_enabled: incognito.checked,
        updated_at: new Date().toISOString()
      })
      .eq("id", user.id).select("visibility, incognito_enabled").maybeSingle();
    if (error) throw error;
    if (!data) throw new Error("Amora could not confirm the privacy change. Refresh and try again.");
    status.textContent = data.incognito_enabled
      ? "Privacy saved. Your profile is hidden from new Discover views and new likes; existing matches can still see you."
      : "Profile visibility and Incognito settings saved.";
    showToast("Your privacy settings have been saved.");
  } catch (error) {
    status.textContent = error.message || "Could not save privacy settings.";
    showToast(error.message || "Could not save privacy settings.");
  } finally {
    button.disabled = false;
    select.disabled = false;
    incognito.disabled = false;
  }
});

async function loadAmoraDiscoveryPreferences() {
  const form = document.getElementById("amoraDiscoveryPreferencesForm");
  const minAge = document.getElementById("amoraPreferredMinAge");
  const maxAge = document.getElementById("amoraPreferredMaxAge");
  const maxDistance = document.getElementById("amoraPreferredMaxDistance");
  const status = document.getElementById("amoraDiscoveryPreferencesStatus");
  const button = document.getElementById("amoraSaveDiscoveryPreferences");
  if (!form || !minAge || !maxAge || !maxDistance || !status || !button || !supabase) return;
  form.querySelectorAll("input, select, button").forEach(control => { control.disabled = true; });
  status.textContent = "Loading your Discover preferences…";
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("Please sign in again.");
    const { data, error } = await supabase.from("member_match_profiles")
      .select("preferred_min_age, preferred_max_age, preferred_max_distance_km")
      .eq("user_id", user.id).maybeSingle();
    if (error) throw error;
    minAge.value = String(data?.preferred_min_age ?? 18);
    maxAge.value = String(data?.preferred_max_age ?? 99);
    maxDistance.value = data?.preferred_max_distance_km == null ? "" : String(data.preferred_max_distance_km);
    status.textContent = "Your Discover preferences are loaded.";
  } catch (error) {
    status.textContent = error.message || "Could not load Discover preferences.";
  } finally {
    form.querySelectorAll("input, select, button").forEach(control => { control.disabled = false; });
  }
}
document.getElementById("amoraDiscoveryPreferencesForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = event.currentTarget;
  const minAgeInput = document.getElementById("amoraPreferredMinAge");
  const maxAgeInput = document.getElementById("amoraPreferredMaxAge");
  const distanceInput = document.getElementById("amoraPreferredMaxDistance");
  const status = document.getElementById("amoraDiscoveryPreferencesStatus");
  const button = document.getElementById("amoraSaveDiscoveryPreferences");
  const minAge = Number(minAgeInput.value);
  const maxAge = Number(maxAgeInput.value);
  const maxDistance = distanceInput.value === "" ? null : Number(distanceInput.value);
  if (!Number.isInteger(minAge) || !Number.isInteger(maxAge) || minAge < 18 || maxAge > 99 || minAge > maxAge) {
    status.textContent = "Choose an age range from 18 to 99, with the minimum no higher than the maximum.";
    return;
  }
  if (maxDistance !== null && ![10, 25, 50, 100, 250, 500, 1000].includes(maxDistance)) {
    status.textContent = "Choose a valid maximum distance.";
    return;
  }
  form.querySelectorAll("input, select, button").forEach(control => { control.disabled = true; });
  status.textContent = "Saving your Discover preferences…";
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("Please sign in again.");
    const values = {
      preferred_min_age: minAge,
      preferred_max_age: maxAge,
      preferred_max_distance_km: maxDistance,
      updated_at: new Date().toISOString()
    };
    const { data: existing, error: lookupError } = await supabase.from("member_match_profiles")
      .select("user_id").eq("user_id", user.id).maybeSingle();
    if (lookupError) throw lookupError;
    const result = existing
      ? await supabase.from("member_match_profiles").update(values).eq("user_id", user.id).select("user_id").maybeSingle()
      : await supabase.from("member_match_profiles").insert({ user_id: user.id, ...values }).select("user_id").maybeSingle();
    if (result.error) throw result.error;
    if (!result.data) throw new Error("Amora could not confirm the saved preferences. Please refresh and try again.");
    status.textContent = "Age and distance preferences saved. Discover will use them for new recommendations.";
    showToast("Your Discover preferences have been saved.");
  } catch (error) {
    status.textContent = error.message || "Could not save Discover preferences.";
    showToast(error.message || "Could not save Discover preferences.");
  } finally {
    form.querySelectorAll("input, select, button").forEach(control => { control.disabled = false; });
  }
});

async function loadAmoraAccountControls() {
  const status = document.getElementById("amoraDiscoverVisibilityStatus");
  const button = document.getElementById("amoraToggleProfileVisibility");
  if (!status || !button || !supabase) return;
  button.disabled = true;
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("Please sign in again.");
    const { data, error } = await supabase.from("profiles")
      .select("is_discoverable").eq("id", user.id).maybeSingle();
    if (error) throw error;
    if (!data) throw new Error("Your profile settings could not be found.");
    button.dataset.discoverable = String(data.is_discoverable !== false);
    button.textContent = data.is_discoverable === false ? "Show my profile" : "Pause my profile";
    status.textContent = data.is_discoverable === false
      ? "Your profile is currently hidden from Discover."
      : "Your profile is currently eligible to appear in Discover.";
    button.disabled = false;
  } catch (error) {
    status.textContent = error.message || "Could not load profile visibility.";
    button.textContent = "Unavailable";
    button.disabled = true;
  }
}
document.getElementById("amoraToggleProfileVisibility")?.addEventListener("click", async event => {
  const button = event.currentTarget;
  const status = document.getElementById("amoraDiscoverVisibilityStatus");
  const nextVisible = button.dataset.discoverable !== "true";
  button.disabled = true;
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("Please sign in again.");
    if (!nextVisible && !window.confirm("Pause your profile? You will disappear from Discover but can still use Amora and turn visibility back on later.")) return;
    const { data: updatedProfile, error } = await supabase.from("profiles")
      .update({ is_discoverable: nextVisible }).eq("id", user.id)
      .select("is_discoverable").maybeSingle();
    if (error) throw error;
    if (!updatedProfile) throw new Error("Amora could not confirm the visibility change. Refresh Settings and try again.");
    button.dataset.discoverable = String(updatedProfile.is_discoverable !== false);
    button.textContent = nextVisible ? "Pause my profile" : "Show my profile";
    status.textContent = nextVisible
      ? "Your profile can now appear in Discover."
      : "Your profile is hidden from Discover. You can still use Amora.";
    showToast(nextVisible ? "Your profile is visible in Discover." : "Your profile is paused.");
  } catch (error) {
    status.textContent = error.message || "Could not update profile visibility.";
    showToast(error.message || "Could not update profile visibility.");
  } finally { button.disabled = false; }
});
document.getElementById("amoraPasswordResetRequestForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = event.currentTarget;
  const button = form.querySelector('button[type="submit"]');
  const email = document.getElementById("amoraPasswordResetEmail").value.trim();
  const status = document.getElementById("amoraPasswordResetRequestStatus");
  if (!email) { status.textContent = "Enter the email address linked to your account."; return; }
  if (!authReady || !supabase) { status.textContent = "Amora is still connecting. Please try again in a moment."; return; }
  button.disabled = true;
  status.textContent = "";
  try {
    const { error } = await supabase.auth.resetPasswordForEmail(email, {
      redirectTo: window.location.origin + window.location.pathname
    });
    if (error) throw error;
    status.textContent = "If an Amora account uses that address, a secure reset link will arrive shortly. Check your inbox and spam folder.";
    showToast("Password reset instructions requested.");
  } catch (error) {
    status.textContent = error.message || "Could not request a password reset. Please try again later.";
  } finally { button.disabled = false; }
});

document.getElementById("amoraPasswordRecoveryForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = event.currentTarget;
  const button = form.querySelector('button[type="submit"]');
  const password = document.getElementById("amoraRecoveryNewPassword").value;
  const confirmation = document.getElementById("amoraRecoveryConfirmPassword").value;
  const status = document.getElementById("amoraPasswordRecoveryStatus");
  if (!authReady || !supabase) { status.textContent = "Amora is still connecting. Please try again in a moment."; return; }
  if (!isAmoraPasswordStrong(password)) { status.textContent = AMORA_PASSWORD_REQUIREMENT; return; }
  if (password !== confirmation) { status.textContent = "The passwords do not match."; return; }
  button.disabled = true;
  status.textContent = "";
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("This reset link is no longer valid. Request a new one.");
    const { error } = await supabase.auth.updateUser({ password });
    if (error) throw error;
    form.reset();
    status.textContent = "Your password has been updated successfully. You are still signed in.";
    showToast("Your password has been reset.");
    navigate("discover");
  } catch (error) {
    status.textContent = error.message || "Could not update your password. Request a new reset link.";
    showToast(error.message || "Could not update your password.");
  } finally { button.disabled = false; }
});

document.getElementById("amoraChangePasswordForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = event.currentTarget, button = form.querySelector('button[type="submit"]');
  const password = document.getElementById("amoraNewPassword").value;
  const confirmation = document.getElementById("amoraConfirmPassword").value;
  const status = document.getElementById("amoraPasswordStatus");
  if (!isAmoraPasswordStrong(password)) { status.textContent = AMORA_PASSWORD_REQUIREMENT; return; }
  if (password !== confirmation) { status.textContent = "The passwords do not match."; return; }
  button.disabled = true;
  try {
    const { error } = await supabase.auth.updateUser({ password });
    if (error) throw error;
    form.reset();
    status.textContent = "Password updated successfully.";
    showToast("Your password has been updated.");
  } catch (error) {
    status.textContent = error.message || "Could not update your password.";
    showToast(error.message || "Could not update your password.");
  } finally { button.disabled = false; }
});
document.getElementById("amoraChangeEmailForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = event.currentTarget, button = form.querySelector('button[type="submit"]');
  const email = document.getElementById("amoraNewEmail").value.trim();
  const status = document.getElementById("amoraEmailStatus");
  button.disabled = true;
  try {
    const { error } = await supabase.auth.updateUser({ email });
    if (error) throw error;
    form.reset();
    status.textContent = "Confirmation requested. Follow the verification instructions sent by email; the address changes only after confirmation.";
    showToast("Check your email to confirm the address change.");
  } catch (error) {
    status.textContent = error.message || "Could not request an email change.";
    showToast(error.message || "Could not request an email change.");
  } finally { button.disabled = false; }
});
document.getElementById("amoraGlobalSignOut")?.addEventListener("click", async event => {
  const button = event.currentTarget;
  if (!window.confirm("Log out this Amora account on all devices?")) return;
  button.disabled = true;
  try {
    const { error } = await supabase.auth.signOut({ scope: "global" });
    if (error) throw error;
    showToast("You have been logged out of all sessions.");
  } catch (error) {
    showToast(error.message || "Could not log out all sessions.");
  } finally { button.disabled = false; }
});
document.getElementById("amoraExportAccountData")?.addEventListener("click", async event => {
  const button = event.currentTarget;
  button.disabled = true;
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) throw new Error("Please sign in again.");
    const [profileResult, detailsResult] = await Promise.all([
      supabase.from("profiles").select("*").eq("id", user.id).maybeSingle(),
      supabase.from("member_profile_public_details").select("*").eq("user_id", user.id).maybeSingle()
    ]);
    if (profileResult.error) throw profileResult.error;
    if (detailsResult.error && !/does not exist|schema cache/i.test(detailsResult.error.message || "")) throw detailsResult.error;
    const exportData = {
      exported_at: new Date().toISOString(),
      account: { id: user.id, email: user.email, created_at: user.created_at },
      profile: profileResult.data,
      profile_details: detailsResult.data || null,
      note: "This export includes basic account and profile records. It does not include private messages, payment-provider records, or private media files."
    };
    const blob = new Blob([JSON.stringify(exportData, null, 2)], { type: "application/json" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = "amora-account-data.json";
    document.body.append(link);
    link.click();
    link.remove();
    window.setTimeout(() => URL.revokeObjectURL(url), 1000);
    showToast("Your account data export is ready.");
  } catch (error) {
    showToast(error.message || "Could not export account data.");
  } finally { button.disabled = false; }
});


// PERMANENT ACCOUNT DELETION — fresh password reauthentication + server-side removal.
document.getElementById("amoraDeleteAccountForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = event.currentTarget;
  const button = form.querySelector('button[type="submit"]');
  const status = document.getElementById("amoraDeleteAccountStatus");
  const password = document.getElementById("amoraDeleteAccountPassword")?.value || "";
  const typedEmail = document.getElementById("amoraDeleteAccountEmail")?.value.trim() || "";
  const phrase = document.getElementById("amoraDeleteAccountPhrase")?.value.trim() || "";
  const acknowledged = document.getElementById("amoraDeleteAccountNoRefund")?.checked === true;

  if (!acknowledged) {
    status.textContent = "Please confirm that completed purchases are non-refundable.";
    return;
  }
  if (phrase !== "DELETE MY AMORA ACCOUNT") {
    status.textContent = "Type DELETE MY AMORA ACCOUNT exactly to continue.";
    return;
  }

  button.disabled = true;
  status.textContent = "Verifying your password…";
  try {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user?.email) throw new Error("Please sign in again with your email and password.");

    if (typedEmail.toLowerCase() !== user.email.toLowerCase()) {
      throw new Error("The email address does not match your signed-in account.");
    }

    // A successful password sign-in refreshes auth_time; the Edge Function
    // independently verifies that the JWT belongs to this same user.
    const { error: reauthError } = await supabase.auth.signInWithPassword({
      email: user.email,
      password
    });
    if (reauthError) throw new Error("Password verification failed. Check your password and try again.");

    status.textContent = "Preparing secure account deletion…";
    const { data, error: deletionError } = await supabase.functions.invoke("delete-account", {
      body: {
        confirmationPhrase: phrase,
        confirmationEmail: typedEmail
      }
    });
    if (deletionError) throw deletionError;
    if (!data?.ok) throw new Error(data?.error || "Account deletion could not be confirmed.");

    status.textContent = data.message || "Your account has been deleted.";
    showToast("Your Amora account has been deleted.");
    try { await supabase.auth.signOut({ scope: "global" }); } catch (signOutError) {
      console.warn("The deleted account could not complete the final sign-out request.", signOutError);
    }
    form.reset();
    window.setTimeout(() => window.location.reload(), 700);
  } catch (error) {
    console.error("Amora account deletion failed:", error);
    status.textContent = error.message || "Account deletion failed. Your account has not been confirmed as deleted.";
    showToast(error.message || "Could not delete your account.");
    button.disabled = false;
  }
});


/* MEMBER NOTIFICATION PREFERENCES */
const amoraNotificationPreferenceFields = {
  likes_matches: "amoraPrefMatches",
  messages: "amoraPrefMessages",
  moments: "amoraPrefMoments",
  community_activity: "amoraPrefCommunity",
  music_discovery: "amoraPrefMusic",
  product_updates: "amoraPrefUpdates",
  group_notifications: "amoraPrefGroupNotifications",
  quiet_hours_enabled: "amoraPrefQuietHours"
};

async function loadAmoraNotificationPreferences() {
  const form = document.getElementById("amoraNotificationPreferencesForm");
  if (!form || !supabase) return;
  const status = document.getElementById("amoraNotificationPreferencesStatus");
  const saveButton = document.getElementById("amoraSaveNotificationPreferences");
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) {
    status.textContent = "Please sign in to manage notification preferences.";
    form.querySelectorAll('input[type="checkbox"]').forEach(input => input.disabled = true);
    saveButton.disabled = true;
    return;
  }

  form.querySelectorAll("input").forEach(input => input.disabled = true);
  saveButton.disabled = true;
  status.textContent = "Loading your saved preferences…";
  const { data, error } = await supabase.from("member_notification_preferences")
    .select("likes_matches, messages, moments, community_activity, music_discovery, product_updates, group_notifications, quiet_hours_enabled, quiet_hours_start, quiet_hours_end, quiet_hours_timezone")
    .eq("user_id", user.id).maybeSingle();

  if (error) {
    status.textContent = "Could not load preferences. Please refresh and try again.";
    showToast(error.message || "Could not load notification preferences.");
    return;
  }

  Object.entries(amoraNotificationPreferenceFields).forEach(([field, id]) => {
    const input = document.getElementById(id);
    if (input) input.checked = data ? data[field] !== false : !["product_updates", "quiet_hours_enabled"].includes(field);
  });
  const quietStart = document.getElementById("amoraQuietHoursStart");
  const quietEnd = document.getElementById("amoraQuietHoursEnd");
  if (quietStart) quietStart.value = data?.quiet_hours_start || "22:00";
  if (quietEnd) quietEnd.value = data?.quiet_hours_end || "08:00";
  const timezoneLabel = document.getElementById("amoraQuietHoursTimezone");
  if (timezoneLabel) timezoneLabel.textContent = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
  form.querySelectorAll("input").forEach(input => input.disabled = false);
  saveButton.disabled = false;
  status.textContent = data ? "Your saved preferences are loaded." : "Default preferences are on. Save to keep them on your account.";
}

document.getElementById("amoraNotificationPreferencesForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = event.currentTarget;
  const button = document.getElementById("amoraSaveNotificationPreferences");
  const status = document.getElementById("amoraNotificationPreferencesStatus");
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) {
    status.textContent = "Please sign in again before saving.";
    return;
  }

  const values = { user_id: user.id, updated_at: new Date().toISOString() };
  Object.entries(amoraNotificationPreferenceFields).forEach(([field, id]) => {
    values[field] = document.getElementById(id)?.checked === true;
  });
  values.quiet_hours_start = document.getElementById("amoraQuietHoursStart")?.value || "22:00";
  values.quiet_hours_end = document.getElementById("amoraQuietHoursEnd")?.value || "08:00";
  if (values.quiet_hours_start === values.quiet_hours_end) {
    showToast("Choose different quiet-hours start and end times.");
    return;
  }
  values.quiet_hours_timezone = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";

  button.disabled = true;
  form.querySelectorAll("input").forEach(input => input.disabled = true);
  status.textContent = "Saving your preferences…";
  try {
    const { error } = await supabase.from("member_notification_preferences")
      .upsert(values, { onConflict: "user_id" });
    if (error) throw error;
    status.textContent = "Your notification preferences have been saved.";
    showToast("Notification preferences saved.");
  } catch (error) {
    status.textContent = "Your preferences could not be saved. Please try again.";
    showToast(error.message || "Could not save notification preferences.");
  } finally {
    button.disabled = false;
    form.querySelectorAll("input").forEach(input => input.disabled = false);
  }
});


// Receive navigation requests from the service worker after a push alert is tapped.
navigator.serviceWorker?.addEventListener("message", event => {
  if (event.data?.type !== "AMORA_NOTIFICATION_NAVIGATE") return;
  const allowedPages = ["notifications", "discover", "messages", "moments", "communities", "events", "music-discovery"];
  if (!allowedPages.includes(event.data.page)) return;
  if (amoraAuthenticated) navigate(event.data.page);
  else showToast("Please sign in to open this Amora notification.");
});


/* OPTIONAL WEB PUSH — permission is requested only after an explicit click. */
const AMORA_VAPID_PUBLIC_KEY = ""; // Set only the public VAPID key after configuring the development sender.
function amoraDecodeVapidKey(base64Url) {
  const padding = "=".repeat((4 - base64Url.length % 4) % 4);
  const raw = atob((base64Url + padding).replace(/-/g, "+").replace(/_/g, "/"));
  return Uint8Array.from(raw, char => char.charCodeAt(0));
}
async function amoraManagePush(action, payload = {}) {
  const { data, error } = await supabase.functions.invoke("manage-push-subscription", {
    body: { action, ...payload }
  });
  if (error) throw new Error(data?.error || error.message || "Push subscription request failed.");
  if (!data?.ok) throw new Error(data?.error || "Push subscription request failed.");
  return data;
}
function initializeAmoraPushControls() {
  const enable = document.getElementById("amoraEnablePushButton");
  const disable = document.getElementById("amoraDisablePushButton");
  const status = document.getElementById("amoraPushStatus");
  if (!enable || !disable || !status || enable.dataset.bound === "true") return;
  enable.dataset.bound = "true";

  enable.addEventListener("click", async () => {
    enable.disabled = true;
    status.textContent = "Checking browser support…";
    try {
      if (!supabase) throw new Error("Please sign in and try again.");
      if (!("serviceWorker" in navigator) || !("PushManager" in window) || !("Notification" in window)) {
        throw new Error("This browser does not support Web Push. Try installing Amora in a supported browser.");
      }
      if (!AMORA_VAPID_PUBLIC_KEY) {
        throw new Error("Push delivery is not configured yet. Your permission has not been requested.");
      }
      const permission = await Notification.requestPermission();
      if (permission !== "granted") throw new Error(permission === "denied"
        ? "Notifications are blocked in your browser settings."
        : "Notification permission was not granted.");
      const registration = await navigator.serviceWorker.register("./service-worker.js");
      let subscription = await registration.pushManager.getSubscription();
      if (!subscription) {
        subscription = await registration.pushManager.subscribe({
          userVisibleOnly: true,
          applicationServerKey: amoraDecodeVapidKey(AMORA_VAPID_PUBLIC_KEY)
        });
      }
      const result = await amoraManagePush("save", { subscription: subscription.toJSON() });
      status.textContent = result.message || "This device is registered for push alerts.";
      showToast("Push alerts enabled on this device.");
    } catch (error) {
      status.textContent = error.message || "Could not enable push alerts.";
    } finally {
      enable.disabled = false;
    }
  });

  disable.addEventListener("click", async () => {
    disable.disabled = true;
    status.textContent = "Disconnecting this device…";
    try {
      if (!("serviceWorker" in navigator)) throw new Error("Service workers are not supported in this browser.");
      const registration = await navigator.serviceWorker.getRegistration("./");
      const subscription = await registration?.pushManager?.getSubscription();
      if (subscription) {
        await amoraManagePush("remove", { endpoint: subscription.endpoint });
        await subscription.unsubscribe();
      }
      status.textContent = "Push alerts are turned off on this device.";
    } catch (error) {
      status.textContent = error.message || "Could not disconnect this device.";
    } finally {
      disable.disabled = false;
    }
  });

  if (!AMORA_VAPID_PUBLIC_KEY) {
    status.textContent = "Push delivery is not configured yet. No permission prompt will appear until setup is complete.";
    enable.disabled = false;
  }
}


/* PRIVATE MEMBER SUPPORT REQUESTS */
document.getElementById("amoraSupportTicketForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const form = event.currentTarget;
  const button = document.getElementById("amoraSupportSubmit");
  const status = document.getElementById("amoraSupportStatus");
  if (!supabase) {
    status.textContent = "Support is not connected yet. Please try again after signing in.";
    return;
  }
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) {
    status.textContent = "Please sign in again before sending a support request.";
    return;
  }
  const values = {
    user_id: user.id,
    category: document.getElementById("amoraSupportCategory").value,
    subject: document.getElementById("amoraSupportSubject").value.trim(),
    message: document.getElementById("amoraSupportMessage").value.trim()
  };
  if (values.subject.length < 4 || values.message.length < 15) {
    status.textContent = "Please add a clear subject and at least 15 characters of detail.";
    return;
  }
  button.disabled = true;
  status.textContent = "Sending your request securely…";
  try {
    const { error } = await supabase.from("amora_support_tickets").insert(values);
    if (error) throw error;
    form.reset();
    status.textContent = "Your support request has been received. You can return to this form if you need to send another.";
    showToast("Support request sent.");
  } catch (error) {
    console.error("Amora support request:", error);
    status.textContent = "We could not send your request. Please try again later.";
    showToast("Support request could not be sent.");
  } finally {
    button.disabled = false;
  }
});


// ADMIN ACTIVITY LOG — restricted RPC; entries are written by database-side audit triggers.
async function refreshAmoraAdminActivity() {
  const status=document.getElementById("amoraAdminActivityStatus"),list=document.getElementById("amoraAdminActivityList");
  if(!status||!list)return;list.replaceChildren();
  if(!amoraVerificationAdmin||!supabase){status.textContent="Administrator access required.";return;}
  status.textContent="Loading recent administrator activity…";
  try{
    const {data,error}=await supabase.rpc("admin_list_activity_log",{p_limit:50});if(error)throw error;
    if(!Array.isArray(data)||!data.length){status.textContent="No audited support activity has been recorded yet.";return;}
    for(const item of data){
      const card=document.createElement("article");card.className="amora-admin-activity-item";
      const title=document.createElement("strong");title.textContent=item.action==="reply"?"Support reply sent":"Support ticket status changed";
      const detail=document.createElement("p");detail.textContent="Ticket "+String(item.ticket_id||"").slice(0,8)+" · "+String(item.previous_status||"—")+" → "+String(item.new_status||"—");
      const actor=document.createElement("small");actor.textContent="Staff account "+String(item.actor_id||"").slice(0,8);
      const when=document.createElement("time");const date=new Date(item.created_at);when.textContent=Number.isNaN(date.getTime())?"Time unavailable":date.toLocaleString("en-KE");
      card.append(title,detail,actor,when);list.append(card);
    }
    status.textContent=data.length+" recent audited event(s) loaded.";
  }catch(error){console.error("Admin activity log:",error);status.textContent="Activity log unavailable: "+(error.message||"apply the staged activity migration in development.");}
}
document.getElementById("refreshAmoraAdminActivity")?.addEventListener("click",refreshAmoraAdminActivity);

// Browser-side diagnostics only; not a substitute for server uptime/security monitoring.
async function refreshAmoraAdminHealth(){
  const status=document.getElementById("amoraAdminHealthStatus"),list=document.getElementById("amoraAdminHealthList");
  if(!status||!list)return;list.replaceChildren();
  if(!amoraVerificationAdmin||!supabase){status.textContent="Administrator access required.";return;}
  status.textContent="Running checks…";const checks=[];
  try{const {data,error}=await supabase.auth.getSession();checks.push({name:"Signed-in session",ok:!error&&!!data?.session,detail:error?"Session lookup failed":data?.session?"Authenticated session available":"No active session"});}
  catch(error){checks.push({name:"Signed-in session",ok:false,detail:error.message||"Session check failed"});}
  try{const {data,error}=await supabase.rpc("is_amora_admin");checks.push({name:"Administrator permission",ok:!error&&data===true,detail:error?"Admin permission check failed":data===true?"Administrator permission confirmed":"Admin permission was not confirmed"});}
  catch(error){checks.push({name:"Administrator permission",ok:false,detail:error.message||"Permission check failed"});}
  try{const registration="serviceWorker" in navigator?await navigator.serviceWorker.getRegistration():null;checks.push({name:"PWA service worker",ok:!!registration,detail:registration?"Service worker registration found":"No service worker registration found in this browser"});}
  catch(error){checks.push({name:"PWA service worker",ok:false,detail:error.message||"Service worker check failed"});}
  const root=document.querySelector("main");checks.push({name:"App interface",ok:!!root&&!!document.getElementById("admin-dashboard"),detail:root?"Main app interface is present":"Main app interface element is missing"});
  for(const check of checks){const row=document.createElement("article");row.className="amora-admin-health-item";const badge=document.createElement("span");badge.className=check.ok?"health-ok":"health-warn";badge.textContent=check.ok?"PASS":"CHECK";const body=document.createElement("div");const name=document.createElement("strong");name.textContent=check.name;const detail=document.createElement("small");detail.textContent=check.detail;body.append(name,detail);row.append(badge,body);list.append(row);}
  status.textContent=checks.filter(x=>x.ok).length+" of "+checks.length+" browser-side checks passed. This is not a full production health or security audit.";
}
document.getElementById("refreshAmoraAdminHealth")?.addEventListener("click",refreshAmoraAdminHealth);


// OWNER-ONLY STAFF ACCESS MANAGEMENT. Staff grants do not elevate the staff user to owner.
async function loadAmoraAdminStaff(){
 const status=document.getElementById("amoraAdminStaffStatus"),list=document.getElementById("amoraAdminStaffList");
 if(!status||!list)return;list.replaceChildren();
 if(!amoraVerificationAdmin||!supabase){status.textContent="Owner administrator access required.";return;}
 status.textContent="Loading staff permissions…";
 try{
  const {data,error}=await supabase.rpc("admin_list_staff_permissions");if(error)throw error;
  if(!Array.isArray(data)||!data.length){status.textContent="No staff permissions have been assigned.";return;}
  for(const item of data){
   const card=document.createElement("article");card.className="amora-admin-staff-item";
   const heading=document.createElement("strong");heading.textContent=item.role.replaceAll("_"," ")+" · "+String(item.user_id);
   const scopes=document.createElement("p");scopes.textContent="Scopes: "+(Array.isArray(item.permissions)?item.permissions.join(", "):"none");
   const created=document.createElement("small");const date=new Date(item.created_at);created.textContent="Granted "+(Number.isNaN(date.getTime())?"date unavailable":date.toLocaleString("en-KE"));
   const revoke=document.createElement("button");revoke.type="button";revoke.className="btn secondary";revoke.textContent="Revoke access";
   revoke.addEventListener("click",async()=>{if(!window.confirm("Revoke this staff member's Amora staff grant?"))return;revoke.disabled=true;try{const {error}=await supabase.rpc("admin_revoke_staff_permissions",{p_user_id:item.user_id});if(error)throw error;showToast("Staff access revoked.");await loadAmoraAdminStaff();}catch(error){showToast(error.message||"Could not revoke staff access.");revoke.disabled=false;}});
   card.append(heading,scopes,created,revoke);list.append(card);
  }
  status.textContent=data.length+" staff permission record(s).";
 }catch(error){console.error("Admin staff permissions:",error);status.textContent="Staff settings unavailable: "+(error.message||"apply the staged staff permissions migration in development.");}
}
document.getElementById("refreshAmoraAdminStaff")?.addEventListener("click",loadAmoraAdminStaff);
document.getElementById("amoraAdminStaffForm")?.addEventListener("submit",async event=>{
 event.preventDefault();
 if(!amoraVerificationAdmin||!supabase){showToast("Owner administrator access required.");return;}
 const form=event.currentTarget,button=form.querySelector('button[type="submit"]');
 const userId=document.getElementById("amoraAdminStaffUserId").value.trim();
 const role=document.getElementById("amoraAdminStaffRole").value;
 const permissions=[...form.querySelectorAll('input[name="amoraStaffScope"]:checked')].map(input=>input.value);
 if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)){showToast("Enter a valid Supabase user UUID.");return;}
 if(!permissions.length){showToast("Choose at least one access scope.");return;}
 button.disabled=true;
 try{
  const {error}=await supabase.rpc("admin_set_staff_permissions",{p_user_id:userId,p_role:role,p_permissions:permissions});
  if(error)throw error;
  form.reset();document.querySelector('input[name="amoraStaffScope"][value="support"]').checked=true;
  showToast("Staff permissions saved. The support scope unlocks the support workspace; other scopes remain locked.");
  await loadAmoraAdminStaff();
 }catch(error){showToast(error.message||"Could not save staff permissions.");}
 finally{button.disabled=false;}
});


// OWNER-ONLY GLOBAL FEATURE SETTINGS. Server RPC validates the owner on every read/write.
const AMORA_GLOBAL_FEATURE_KEYS=["discover_enabled","moments_enabled","communities_enabled","group_dates_enabled","events_enabled","music_enabled","premium_memberships_enabled","maintenance_mode"];
async function loadAmoraGlobalSettings(){
 const status=document.getElementById("amoraGlobalSettingsStatus"),form=document.getElementById("amoraGlobalSettingsForm");
 if(!status||!form)return;
 if(!amoraVerificationAdmin||!supabase){status.textContent="Owner administrator access required.";return;}
 status.textContent="Loading global platform settings…";
 try{
  const {data,error}=await supabase.rpc("admin_get_global_settings");if(error)throw error;
  const settings=data&&typeof data==="object"?data:{};
  form.querySelectorAll('input[name="amoraGlobalFeature"]').forEach(input=>{
   input.checked=typeof settings[input.value]==="boolean"?settings[input.value]:input.value!=="maintenance_mode";
  });
  status.textContent="Global settings loaded. Save to publish changes to the central settings store.";
 }catch(error){console.error("Global settings:",error);status.textContent="Settings unavailable: "+(error.message||"apply the staged global-settings migration in development.");}
}
document.getElementById("refreshAmoraGlobalSettings")?.addEventListener("click",loadAmoraGlobalSettings);
document.getElementById("amoraGlobalSettingsForm")?.addEventListener("submit",async event=>{
 event.preventDefault();
 if(!amoraVerificationAdmin||!supabase){showToast("Owner administrator access required.");return;}
 const form=event.currentTarget,button=form.querySelector('button[type="submit"]');
 const settings={};
 form.querySelectorAll('input[name="amoraGlobalFeature"]').forEach(input=>{
  if(AMORA_GLOBAL_FEATURE_KEYS.includes(input.value))settings[input.value]=input.checked;
 });
 button.disabled=true;
 try{
  const {error}=await supabase.rpc("admin_set_global_settings",{p_settings:settings});
  if(error)throw error;
  await loadAmoraPublicSettings();
  showToast("Global settings saved and refreshed across this app session.");
  document.getElementById("amoraGlobalSettingsStatus").textContent="Saved. Feature routes and maintenance mode now follow the central settings.";
 }catch(error){showToast(error.message||"Could not save global settings.");document.getElementById("amoraGlobalSettingsStatus").textContent=error.message||"Settings could not be saved.";}
 finally{button.disabled=false;}
});


// OWNER-ONLY STAFF PERMISSION AUDIT HISTORY.
async function loadAmoraStaffAudit(){
 const status=document.getElementById("amoraStaffAuditStatus"),list=document.getElementById("amoraStaffAuditList");
 if(!status||!list)return;
 list.replaceChildren();
 if(!amoraVerificationAdmin||!supabase){status.textContent="Owner administrator access required.";return;}
 status.textContent="Loading staff access audit history…";
 try{
  const {data,error}=await supabase.rpc("admin_list_staff_permission_audit",{p_limit:50});
  if(error)throw error;
  if(!Array.isArray(data)||!data.length){status.textContent="No staff permission changes recorded.";return;}
  for(const item of data){
   const card=document.createElement("article");card.className="amora-admin-staff-item";
   const heading=document.createElement("strong");
   heading.textContent=String(item.action||"change").replaceAll("_"," ")+" · "+(item.target_user_id||"deleted account");
   const details=document.createElement("p");
   details.textContent=(item.role||"role unavailable")+" · Scopes: "+(Array.isArray(item.permissions)?item.permissions.join(", "):"none");
   const actor=document.createElement("small");actor.textContent="Changed by "+(item.actor_id||"system")+" · "+new Date(item.created_at).toLocaleString("en-KE");
   card.append(heading,details,actor);list.append(card);
  }
  status.textContent=data.length+" recent staff permission event(s).";
 }catch(error){console.error("Staff permission audit:",error);status.textContent="Audit history unavailable: "+(error.message||"apply the staged staff audit migration in development.");}
}
document.getElementById("refreshAmoraStaffAudit")?.addEventListener("click",loadAmoraStaffAudit);
