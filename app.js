
const pages = [...document.querySelectorAll(".page")];
const nav = document.getElementById("mainNav");
const menuToggle = document.getElementById("menuToggle");
const toast = document.getElementById("toast");
let amoraAuthenticated = false;
let discoverEntitlement = {
  plan: "free",
  dailyLikesLimit: 25,
  dailyLikesUsed: 0,
  dailySuperLikesLimit: 1,
  dailySuperLikesUsed: 0,
  dailyPriorityLikesLimit: 0,
  dailyPriorityLikesUsed: 0,
  dailyUndoLimit: 1,
  dailyUndoUsed: 0,
  hasUndoablePass: false
};

function updateDiscoverEntitlementUi() {
  const status = document.getElementById("discoverEntitlementStatus");
  const likesRemaining = discoverEntitlement.dailyLikesLimit === null
    ? null
    : Math.max(0, discoverEntitlement.dailyLikesLimit - discoverEntitlement.dailyLikesUsed);
  const superRemaining = Math.max(0, discoverEntitlement.dailySuperLikesLimit - discoverEntitlement.dailySuperLikesUsed);
  const priorityRemaining = Math.max(0, discoverEntitlement.dailyPriorityLikesLimit - discoverEntitlement.dailyPriorityLikesUsed);
  const undoRemaining = discoverEntitlement.dailyUndoLimit === null
    ? null
    : Math.max(0, discoverEntitlement.dailyUndoLimit - discoverEntitlement.dailyUndoUsed);

  if (status) {
    const likesText = likesRemaining === null ? "Unlimited Likes" : `${likesRemaining} Likes left`;
    const priorityText = discoverEntitlement.dailyPriorityLikesLimit > 0
      ? `${priorityRemaining} Priority Likes left`
      : "Priority Likes with VIP/Premium";
    const undoText = undoRemaining === null ? "Unlimited Undo Passes" : `${undoRemaining} Undo Passes left`;
    status.textContent = `${discoverEntitlement.plan.toUpperCase()} · ${likesText} · ${superRemaining} Super Likes left · ${priorityText} · ${undoText} · Resets at midnight UTC`;
  }

  document.querySelectorAll(".discover-like-button").forEach(button => {
    button.disabled = likesRemaining === 0;
    button.textContent = likesRemaining === null ? "♡ Like" : `♡ Like (${likesRemaining} left)`;
  });
  document.querySelectorAll(".discover-super-like-button").forEach(button => {
    button.disabled = superRemaining === 0 || likesRemaining === 0;
    button.textContent = likesRemaining === 0
      ? "⭐ Super Like (daily like limit reached)"
      : `⭐ Super Like (${superRemaining} left)`;
  });
  document.querySelectorAll(".discover-priority-like-button").forEach(button => {
    button.disabled = priorityRemaining === 0 || likesRemaining === 0;
    button.textContent = likesRemaining === 0
      ? "⚡ Priority Like (daily like limit reached)"
      : `⚡ Priority Like (${priorityRemaining} left)`;
  });
  const undoButton = document.getElementById("discoverUndoPass");
  if (undoButton) {
    undoButton.disabled = undoRemaining === 0 || !discoverEntitlement.hasUndoablePass;
    undoButton.textContent = !discoverEntitlement.hasUndoablePass
      ? "↶ Undo last pass (none to undo)"
      : undoRemaining === null
        ? "↶ Undo last pass (unlimited)"
        : `↶ Undo last pass (${undoRemaining} left)`;
  }
}

function updateAmoraAccess(user) {
  amoraAuthenticated = !!user;
  const memberQuickNav = document.querySelector(".global-feature-nav");
  if (memberQuickNav) memberQuickNav.hidden = !amoraAuthenticated;
  document.querySelectorAll("#mainNav [data-page]").forEach(control => {
    const page = control.dataset.page;
    const publicNav = ["home", "login", "signup"].includes(page);
    control.hidden = amoraAuthenticated ? publicNav : !publicNav;
  });
  document.querySelectorAll("[data-page]").forEach(control => {
    if (control.closest("#mainNav") || control.classList.contains("brand")) return;
    const page = control.dataset.page;
    const publicAction = ["home", "login", "signup"].includes(page);
    control.hidden = !amoraAuthenticated && !publicAction;
  });
}

function updateAccountSessionStatus(user) {
  const statusText = document.getElementById("accountSessionStatusText");
  if (!statusText) return;
  if (!user) {
    statusText.textContent = "Signed out on this device.";
    return;
  }
  const email = String(user.email || "Amora member");
  const emailConfirmed = Boolean(user.email_confirmed_at || user.confirmed_at);
  statusText.textContent = `${email} · ${emailConfirmed ? "Email confirmed" : "Email confirmation pending"} · Signed in on this device.`;
}

function showToast(message) {
  if (!toast) return;
  toast.textContent = message;
  toast.classList.add("show");
  window.clearTimeout(showToast.timer);
  showToast.timer = window.setTimeout(() => toast.classList.remove("show"), 4200);
}

function navigate(pageId) {
  if (!amoraAuthenticated && !["home", "login", "signup", "terms"].includes(pageId)) {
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
      if (isCurrentPage) control.setAttribute("aria-current", "page");
      else control.removeAttribute("aria-current");
    }
  });

  setMainMenuOpen(false);
  window.scrollTo({ top: 0, behavior: "smooth" });
}

// HOMEPAGE PHOTO SLIDESHOW — pauses for reduced motion, focus and hover.
(() => {
  const slides = [...document.querySelectorAll(".hc-hero-photo")];
  const dots = [...document.querySelectorAll("[data-hero-slide]")];
  const hero = document.querySelector(".hc-hero");
  if (slides.length < 2) return;

  let activeSlide = 0;
  let slideTimer;
  const motionPreference = window.matchMedia("(prefers-reduced-motion: reduce)");

  const showSlide = index => {
    activeSlide = (index + slides.length) % slides.length;
    slides.forEach((slide, i) => slide.classList.toggle("is-active", i === activeSlide));
    dots.forEach((dot, i) => {
      dot.classList.toggle("active", i === activeSlide);
      if (i === activeSlide) dot.setAttribute("aria-current", "true");
      else dot.removeAttribute("aria-current");
    });
  };

  const stopTimer = () => window.clearInterval(slideTimer);
  const restartTimer = () => {
    stopTimer();
    if (document.hidden || motionPreference.matches ||
        hero?.matches(":hover") || hero?.contains(document.activeElement)) return;
    slideTimer = window.setInterval(() => showSlide(activeSlide + 1), 5000);
  };

  dots.forEach(dot => dot.addEventListener("click", () => {
    showSlide(Number(dot.dataset.heroSlide));
    restartTimer();
  }));

  hero?.addEventListener("mouseenter", stopTimer);
  hero?.addEventListener("mouseleave", restartTimer);
  hero?.addEventListener("focusin", stopTimer);
  hero?.addEventListener("focusout", () => window.setTimeout(restartTimer, 0));

  document.addEventListener("visibilitychange", restartTimer);
  if (typeof motionPreference.addEventListener === "function") {
    motionPreference.addEventListener("change", restartTimer);
  } else if (typeof motionPreference.addListener === "function") {
    motionPreference.addListener(restartTimer);
  }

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

function updateSelectedPlanNotice() {
  const plan = localStorage.getItem("amoraSelectedPlan") || "free";

  const planNames = {
    free: "Free",
    plus: "Plus — KSh 299/month",
    vip: "VIP — KSh 499/month",
    premium: "Premium — KSh 799/month"
  };

  if (selectedPlanNotice) {
    selectedPlanNotice.textContent =
      `Selected plan: ${planNames[plan] || planNames.free}`;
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



function setMainMenuOpen(open, restoreFocus = false) {
  if (!nav || !menuToggle) return;
  nav.classList.toggle("open", open);
  menuToggle.setAttribute("aria-expanded", String(open));
  menuToggle.setAttribute("aria-label", open ? "Close navigation" : "Open navigation");
  if (open) {
    const firstLink = nav.querySelector('button:not([hidden]), a:not([hidden])');
    firstLink?.focus();
  } else if (restoreFocus) {
    menuToggle.focus();
  }
}

menuToggle?.addEventListener("click", () => {
  setMainMenuOpen(menuToggle.getAttribute("aria-expanded") !== "true");
});

document.addEventListener("keydown", event => {
  if (event.key === "Escape" && nav?.classList.contains("open")) {
    setMainMenuOpen(false, true);
  }
});

document.addEventListener("pointerdown", event => {
  if (!nav?.classList.contains("open")) return;
  if (nav.contains(event.target) || menuToggle?.contains(event.target)) return;
  setMainMenuOpen(false);
});

updateSelectedPlanNotice();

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

let activePaymentReference = null;
const paymentCallbackParams = new URLSearchParams(window.location.search);
if (paymentCallbackParams.get("payment") === "callback") {
  const paymentReference = paymentCallbackParams.get("reference") || paymentCallbackParams.get("trxref");
  if (paymentReference) {
    activePaymentReference = paymentReference;
    localStorage.setItem("amoraPaymentReference", paymentReference);
  }
  window.history.replaceState({}, document.title, window.location.pathname + window.location.hash);
}

async function loadPaymentHistory(user) {
  const list = document.getElementById("paymentHistoryList");
  if (!list || !user || !supabase) return;
  list.replaceChildren();
  const [membershipResult, skinResult] = await Promise.all([
    supabase.from("membership_payments")
      .select("reference,plan,amount_kes,currency,status,created_at,paid_at")
      .eq("user_id", user.id)
      .order("created_at", { ascending: false })
      .limit(20),
    supabase.from("profile_skin_purchases")
      .select("reference,skin_id,amount_kes,currency,status,created_at,paid_at")
      .eq("user_id", user.id)
      .order("created_at", { ascending: false })
      .limit(20)
  ]);
  if (membershipResult.error) throw membershipResult.error;
  if (skinResult.error) throw skinResult.error;

  const entries = [
    ...(membershipResult.data || []).map(item => ({ ...item, product: String(item.plan || "").toUpperCase() + " membership" })),
    ...(skinResult.data || []).map(item => ({ ...item, product: item.skin_id === "obsidian-diamond" ? "Obsidian Diamond skin" : "Profile skin" }))
  ].sort((left, right) => Date.parse(right.created_at) - Date.parse(left.created_at)).slice(0,20);

  if (!entries.length) {
    list.textContent = "No payment transactions yet.";
    return;
  }
  entries.forEach(entry => {
    const row = document.createElement("article");
    row.className = "payment-history-item";
    const title = document.createElement("strong");
    title.textContent = entry.product;
    const amount = document.createElement("span");
    amount.textContent = "KSh " + Number(entry.amount_kes).toLocaleString() + " " + String(entry.currency || "KES");
    const status = document.createElement("span");
    status.className = "payment-history-status status-" + String(entry.status || "unknown").replace(/[^a-z_]/g,"");
    status.textContent = String(entry.status || "unknown").replaceAll("_"," ");
    const date = document.createElement("small");
    date.textContent = new Date(entry.paid_at || entry.created_at).toLocaleString();
    const reference = document.createElement("small");
    reference.textContent = "Reference: " + entry.reference;
    row.append(title, amount, status, date, reference);
    list.append(row);
  });
}

async function loadPaymentStatus(user) {
  const message = document.getElementById("paymentStatusMessage");
  const details = document.getElementById("paymentStatusDetails");
  if (!message || !details || !user || !supabase) return;
  message.textContent = "We're checking your Paystack payment.";
  details.textContent = "";
  try {
    await loadPaymentHistory(user);
  } catch (historyError) {
    console.warn("Payment history unavailable:", historyError);
  }
  const reference = activePaymentReference || localStorage.getItem("amoraPaymentReference");
  if (!reference) {
    message.textContent = "Your recent Amora payment activity is shown below.";
    return;
  }
  try {
    if (reference) {
      const { data: skinPayment, error: skinError } = await supabase
        .from("profile_skin_purchases")
        .select("reference,skin_id,amount_kes,currency,status")
        .eq("user_id", user.id)
        .eq("reference", reference)
        .maybeSingle();
      if (skinError) throw skinError;
      if (skinPayment) {
        details.textContent = skinPayment.skin_id + " · KSh " + Number(skinPayment.amount_kes).toLocaleString() + " · Reference: " + skinPayment.reference;
        if (skinPayment.status === "successful") {
          message.textContent = "Skin purchase confirmed. Your new skin is ready.";
          localStorage.removeItem("amoraPaymentReference");
          activePaymentReference = null;
          await loadProfileSkins(user);
        } else if (skinPayment.status === "pending") {
          message.textContent = "Your skin payment is awaiting confirmation. Please don't start another checkout yet; refresh shortly.";
        } else {
          message.textContent = "This skin payment was not completed. You can retry after confirming the status.";
          localStorage.removeItem("amoraPaymentReference");
          activePaymentReference = null;
        }
        return;
      }
    }

    let query = supabase.from("membership_payments")
      .select("reference,plan,amount_kes,currency,status,created_at")
      .eq("user_id", user.id)
      .order("created_at", { ascending: false })
      .limit(1);
    if (reference) query = query.eq("reference", reference);
    const { data, error } = await query.maybeSingle();
    if (error) throw error;
    if (!data) {
      message.textContent = "We couldn't find a payment record for this return.";
      details.textContent = reference ? "Keep this reference for support: " + reference : "If you completed checkout, contact Amora support before trying again.";
      return;
    }
    details.textContent = data.plan.toUpperCase() + " · KSh " + Number(data.amount_kes).toLocaleString() + " · Reference: " + data.reference;
    if (data.status === "successful") {
      message.textContent = "Payment confirmed. Your " + data.plan.toUpperCase() + " membership payment was received.";
      localStorage.removeItem("amoraPaymentReference");
      activePaymentReference = null;
      await loadMemberDashboard(user);
      await loadProfileSkins(user);
    } else if (data.status === "pending") {
      message.textContent = "Your payment is awaiting confirmation. Please don't start another checkout yet; refresh this page shortly.";
    } else {
      message.textContent = "This payment was not completed. You can return to Membership plans and try again after confirming the status.";
      localStorage.removeItem("amoraPaymentReference");
      activePaymentReference = null;
    }
  } catch (error) {
    console.error("Payment status lookup error:", error);
    message.textContent = "We couldn't check the payment status right now.";
    details.textContent = error.message || "Please refresh later or contact support.";
  }
}

document.getElementById("viewPaymentHistory")?.addEventListener("click", async event => {
  event.preventDefault();
  event.stopPropagation();
  if (!authReady || !supabase) {
    showToast("Please wait while Amora connects.");
    return;
  }
  const { data: { user }, error } = await supabase.auth.getUser();
  if (error || !user) {
    showToast("Log in to view your payment history.");
    navigate("login");
    return;
  }
  navigate("payment-status");
  await loadPaymentStatus(user);
});

document.getElementById("refreshPaymentStatus")?.addEventListener("click", async event => {
  const button = event.currentTarget;
  if (!authReady || !supabase) { showToast("Please wait while Amora connects."); return; }
  const { data: { user }, error } = await supabase.auth.getUser();
  if (error || !user) { showToast("Log in to check your payment status."); navigate("login"); return; }
  button.disabled = true;
  await loadPaymentStatus(user);
  button.disabled = false;
});

// MEMBERSHIP PAYMENT CHECKOUT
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

// ONE-TIME OBSIDIAN DIAMOND CHECKOUT
async function beginSkinCheckout(skinId) {
  if (skinId !== "obsidian-diamond") throw new Error("Invalid skin purchase.");
  const { data, error } = await supabase.functions.invoke("initialize-paystack-payment", {
    body: { product: "obsidian-diamond" }
  });
  if (error) throw error;
  if (!data?.authorization_url) throw new Error(data?.error || "Could not open skin checkout.");
  const checkoutUrl = new URL(data.authorization_url);
  if (checkoutUrl.protocol !== "https:" ||
      !(checkoutUrl.hostname === "paystack.com" || checkoutUrl.hostname.endsWith(".paystack.com"))) {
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
      localStorage.removeItem("amoraPaymentReference");
      activePaymentReference = null;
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
      localStorage.removeItem("amoraPaymentReference");
      activePaymentReference = null;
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
// DISCOVER MEMBERS

async function openMemberProfile(profile) {
  const dialog = document.getElementById("memberProfileDialog");
  const content = document.getElementById("memberProfileDialogContent");
  if (!dialog || !content || !profile || !supabase) return;

  content.replaceChildren();
  const loading = document.createElement("p");
  loading.className = "muted";
  loading.textContent = "Loading profile…";
  content.append(loading);
  if (!dialog.open) dialog.showModal();

  const heading = document.createElement("div");
  heading.className = "member-profile-dialog-heading";
  if (profile.avatar_url) {
    const avatar = document.createElement("img");
    avatar.src = profile.avatar_url;
    avatar.alt = "";
    heading.append(avatar);
  }
  const identity = document.createElement("div");
  const title = document.createElement("h2");
  title.id = "memberProfileDialogTitle";
  title.textContent = profile.display_name || profile.username || "Amora member";
  identity.append(title);
  const username = document.createElement("p");
  username.textContent = profile.username ? "@" + profile.username.replace(/^@/, "") : "";
  identity.append(username);
  if (profile.is_verified) {
    const verified = document.createElement("span");
    verified.className = "profile-verified-label";
    verified.textContent = "✓ Verified";
    identity.append(verified);
  }
  heading.append(identity);

  const body = document.createElement("div");
  body.className = "member-profile-dialog-body";
  const bio = document.createElement("p");
  bio.textContent = profile.bio || "This member hasn't added a bio yet.";
  body.append(bio);
  if (profile.country) {
    const country = document.createElement("p");
    country.className = "muted";
    country.textContent = profile.country;
    body.append(country);
  }

  content.replaceChildren(heading, body);

  try {
    const [galleryResult, detailsResult, membershipResult] = await Promise.all([
      supabase.from("member_profile_gallery")
        .select("storage_path,caption,position,created_at")
        .eq("user_id", profile.id)
        .order("position", { ascending: true })
        .order("created_at", { ascending: true }),
      supabase.from("member_profile_public_details")
        .select("favorite_music,education,occupation,languages,prompt_one,prompt_one_answer,prompt_two,prompt_two_answer")
        .eq("user_id", profile.id)
        .maybeSingle(),
      supabase.rpc("get_amora_visible_profile_memberships", { p_user_ids: [profile.id] })
    ]);

    if (galleryResult.error) console.warn("Member gallery unavailable:", galleryResult.error);
    if (detailsResult.error) console.warn("Member public details unavailable:", detailsResult.error);
    if (membershipResult.error) console.warn("Member membership label unavailable:", membershipResult.error);

    const plan = membershipResult.data?.[0]?.plan;
    if (plan && plan !== "free") {
      const badge = document.createElement("span");
      badge.className = "membership-badge " + plan + "-badge";
      badge.textContent = plan.toUpperCase() + " MEMBER";
      body.append(badge);
    }

    const details = detailsResult.data;
    if (details) {
      const detailPairs = [
        ["Favorite music", details.favorite_music],
        ["Education", details.education],
        ["Occupation", details.occupation],
        ["Languages", Array.isArray(details.languages) ? details.languages.join(", ") : ""]
      ];
      detailPairs.forEach(([label, value]) => {
        if (!value) return;
        const row = document.createElement("p");
        const strong = document.createElement("strong");
        strong.textContent = label + ": ";
        row.append(strong, document.createTextNode(value));
        body.append(row);
      });

      [["prompt_one", "prompt_one_answer"], ["prompt_two", "prompt_two_answer"]].forEach(([promptKey, answerKey]) => {
        if (!details[promptKey] || !details[answerKey]) return;
        const prompt = document.createElement("blockquote");
        const question = document.createElement("strong");
        question.textContent = details[promptKey];
        const answer = document.createElement("p");
        answer.textContent = details[answerKey];
        prompt.append(question, answer);
        body.append(prompt);
      });
    }

    const gallery = galleryResult.data || [];
    if (gallery.length) {
      const galleryHeading = document.createElement("h3");
      galleryHeading.textContent = "Photo gallery";
      body.append(galleryHeading);
      const grid = document.createElement("div");
      grid.className = "member-profile-dialog-gallery";
      for (const photo of gallery) {
        const { data: signed, error: signedError } = await supabase.storage
          .from("profile-media")
          .createSignedUrl(photo.storage_path, 60 * 60);
        if (signedError || !signed?.signedUrl) continue;
        const image = document.createElement("img");
        image.src = signed.signedUrl;
        image.alt = photo.caption || "Profile gallery photo";
        image.loading = "lazy";
        grid.append(image);
      }
      if (grid.children.length) body.append(grid);
    }
  } catch (error) {
    console.warn("Could not load all member profile details:", error);
  }
}

const memberProfileDialog = document.getElementById("memberProfileDialog");
document.getElementById("closeMemberProfileDialog")?.addEventListener("click", () => memberProfileDialog?.close());
memberProfileDialog?.addEventListener("click", event => {
  if (event.target === memberProfileDialog) memberProfileDialog.close();
});

async function loadDiscover(user) {
  const status = document.getElementById("discoverStatus");
  const grid = document.getElementById("profileGrid");

  if (!status || !grid) return;

  grid.replaceChildren();

  if (!user) {
    status.textContent = "Log in to discover Amora members.";
    return;
  }

  status.textContent = "Finding members...";

  try {
    const { data: myMatchProfile, error: myMatchProfileError } = await supabase
      .from("member_match_profiles")
      .select("birth_date")
      .eq("user_id", user.id)
      .maybeSingle();
    if (myMatchProfileError) throw myMatchProfileError;
    if (!myMatchProfile?.birth_date) {
      status.textContent = "A date of birth is required for age-safe recommendations. Contact support if your profile is missing it.";
      return;
    }
    let discoverPlan = "free";
    discoverEntitlement = {
      plan: "free",
      dailyLikesLimit: 25,
      dailyLikesUsed: 0,
      dailySuperLikesLimit: 1,
      dailySuperLikesUsed: 0,
      dailyPriorityLikesLimit: 0,
      dailyPriorityLikesUsed: 0,
      dailyUndoLimit: 1,
      dailyUndoUsed: 0,
      hasUndoablePass: false
    };
    const { data: entitlementData, error: entitlementError } = await supabase.rpc("get_amora_entitlement_status");
    if (!entitlementError && entitlementData) {
      discoverEntitlement = {
        plan: String(entitlementData.plan || "free"),
        dailyLikesLimit: entitlementData.daily_likes_limit == null
          ? (entitlementData.daily_likes_limit === null ? null : 25)
          : Number(entitlementData.daily_likes_limit),
        dailyLikesUsed: Number(entitlementData.daily_likes_used || 0),
        dailySuperLikesLimit: Number(entitlementData.daily_super_likes_limit ?? 1),
        dailySuperLikesUsed: Number(entitlementData.daily_super_likes_used || 0),
        dailyPriorityLikesLimit: Number(entitlementData.daily_priority_likes_limit || 0),
        dailyPriorityLikesUsed: Number(entitlementData.daily_priority_likes_used || 0),
        dailyUndoLimit: entitlementData.daily_undo_limit === null ? null : Number(entitlementData.daily_undo_limit ?? 1),
        dailyUndoUsed: Number(entitlementData.daily_undo_used || 0),
        hasUndoablePass: entitlementData.has_undoable_pass === true
      };
      discoverPlan = discoverEntitlement.plan;
    }
    updateDiscoverEntitlementUi();

    const { data, error } = await supabase
      .rpc("get_amora_recommendations")
      .limit(30);

    if (error) throw error;

    const profiles = data || [];
    if (profiles.length === 0) {
      status.textContent = "No suitable members yet. Check your preferences or come back later.";
      return;
    }

    const memberIds = profiles.map(profile => profile.id);

    // The selection table is owner-readable only. Use the safe RPC so Discover
    // displays a skin only while its membership or one-time purchase is valid.
    const { data: skinSelections, error: skinError } = await supabase.rpc(
      "get_amora_visible_profile_skin_selections",
      { p_user_ids: memberIds }
    );

    if (skinError) console.warn("Discover skin lookup:", skinError);

    const skinMap = new Map(
      (skinSelections || []).map(item => [item.user_id, item.skin_id])
    );

    status.textContent = "Discover members and find your connection.";

    profiles.forEach((profile, profileIndex) => {
      const card = document.createElement("article");
      card.className = profile.is_daily_pick ? "profile-card discover-featured-card" : "profile-card discover-mini-card";
      card.dataset.gender = profile.gender || "";
      card.dataset.age = profile.age == null ? "" : String(profile.age);
      card.dataset.country = String(profile.country || "").toLowerCase();
      card.dataset.searchText = [
        profile.display_name,
        profile.username,
        profile.country,
        profile.bio,
        ...(Array.isArray(profile.common_interests) ? profile.common_interests : [])
      ].filter(Boolean).join(" ").toLowerCase();
      card.dataset.online = onlineUserIds.has(profile.id) ? "true" : "false";
      card.dataset.verified = profile.is_verified ? "true" : "false";

      const skin = skinMap.get(profile.id) || "classic-crown";
      card.append(createMemberAvatar(profile, skin));

      const name = document.createElement("h3");
      name.textContent = profile.display_name || profile.username;
      card.append(name);

      const online = document.createElement("span");
      online.className = "online-status";
      online.textContent = onlineUserIds.has(profile.id)
        ? "🟢 Online"
        : "⚫ Offline";
      card.append(online);

      if (profile.is_verified) {
        const verified = document.createElement("span");
        verified.className = "profile-verified-label";
        verified.textContent = "✓ Verified";
        card.append(verified);
      }

      if (profile.age || profile.gender) {
        const ageGender = document.createElement("p");
        ageGender.className = "muted";
        ageGender.textContent = [profile.age ? profile.age + " years" : "", profile.gender || ""].filter(Boolean).join(" · ");
        card.append(ageGender);
      }

      if (profile.is_daily_pick) {
        const dailyPick = document.createElement("span");
        dailyPick.className = "tag daily-pick-tag";
        dailyPick.textContent = "Daily pick";
        card.append(dailyPick);
      }

      const compatibilityScore = Number(profile.compatibility_score);
      if (Number.isFinite(compatibilityScore) && compatibilityScore > 0) {
        const compatibility = document.createElement("p");
        compatibility.className = "discover-compatibility-score";
        compatibility.textContent = "Compatibility: " + compatibilityScore + "%";
        card.append(compatibility);
      } else if (Number.isFinite(compatibilityScore)) {
        const compatibility = document.createElement("p");
        compatibility.className = "discover-compatibility-score muted";
        compatibility.textContent = "No shared signals yet. More profile details can improve compatibility insights.";
        card.append(compatibility);
      }

      if (Array.isArray(profile.shared_interests) && profile.shared_interests.length) {
        const shared = document.createElement("p");
        shared.className = "discover-shared-interests";
        shared.textContent = "Shared interests: " + profile.shared_interests.join(", ");
        card.append(shared);
      }

      if (profile.country) {
        const country = document.createElement("p");
        country.textContent = profile.country;
        card.append(country);
      }

      const bio = document.createElement("p");
      bio.textContent = profile.bio || "No bio added yet.";
      card.append(bio);

      const tag = document.createElement("span");
      tag.className = "tag";
      tag.textContent = "Amora member";
      card.append(tag);
      const reasons = document.createElement("p");
      reasons.className = "discover-match-reasons";
      if (Array.isArray(profile.match_reasons) && profile.match_reasons.length) {
        reasons.textContent = "Why this match: " + profile.match_reasons.join(" · ");
      } else {
        reasons.textContent = "Why this match: no shared signals are available yet.";
      }
      card.append(reasons);

      const viewProfileButton = document.createElement("button");
      viewProfileButton.type = "button";
      viewProfileButton.className = "btn secondary";
      viewProfileButton.textContent = "View profile";
      viewProfileButton.addEventListener("click", () => openMemberProfile(profile));
      card.append(viewProfileButton);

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
      likeButton.className = "btn primary discover-like-button";
      likeButton.textContent = "♡ Like";

      const superLikeButton = document.createElement("button");
      superLikeButton.type = "button";
      superLikeButton.className = "btn secondary discover-super-like-button";
      superLikeButton.textContent = "⭐ Super Like";

      let priorityLikeButton = null;
      if (discoverPlan === "vip" || discoverPlan === "premium") {
        priorityLikeButton = document.createElement("button");
        priorityLikeButton.type = "button";
        priorityLikeButton.className = "btn secondary discover-priority-like-button";
        priorityLikeButton.textContent = "⚡ Priority Like";
      }

      const actionButtons = [passButton, likeButton, superLikeButton, priorityLikeButton].filter(Boolean);
      async function runDiscoverLikeAction(button, rpcName, label) {
        actionButtons.forEach(item => item.disabled = true);
        try {
          const { data: sent, error } = await supabase.rpc(rpcName, {
            p_to_user_id: profile.id
          });
          if (error) throw error;
          if (sent === true) {
            // Every Like variant creates a profile_likes row, so all consume
            // the shared daily Like allowance as well as their own special quota.
            if (discoverEntitlement.dailyLikesLimit !== null) {
              discoverEntitlement.dailyLikesUsed++;
            }
            if (rpcName === "send_amora_super_like") {
              discoverEntitlement.dailySuperLikesUsed++;
            } else if (rpcName === "send_amora_priority_like") {
              discoverEntitlement.dailyPriorityLikesUsed++;
            }
          }

          const firstUser = user.id < profile.id ? user.id : profile.id;
          const secondUser = user.id < profile.id ? profile.id : user.id;
          const { data: match, error: matchError } = await supabase
            .from("matches")
            .select("id")
            .eq("user_a", firstUser)
            .eq("user_b", secondUser)
            .maybeSingle();
          if (matchError) throw matchError;

          card.remove();
          updateDiscoverEntitlementUi();
          applyDiscoverFilters();
          if (match) {
            showToast("It's a match! You can now start chatting.");
            await loadMatchedConversations(user);
          } else if (sent === false) {
            showToast(`You've already sent this ${label.toLowerCase()}.`);
          } else {
            showToast(`${label} sent successfully!`);
          }
          if (!grid.children.length) status.textContent = "You're all caught up!";
        } catch (error) {
          console.error(label + " error:", error);
          showToast(error.message || `Could not send your ${label.toLowerCase()}.`);
          actionButtons.forEach(item => item.disabled = false);
          updateDiscoverEntitlementUi();
        }
      }

      passButton.addEventListener("click", async () => {
        actionButtons.forEach(item => item.disabled = true);

        try {
          const { data: passed, error } = await supabase.rpc("send_amora_pass", {
            p_to_user_id: profile.id
          });

          if (error) throw error;

          card.remove();
          applyDiscoverFilters();
          showToast(passed === false ? "This profile was already passed." : "Profile passed.");

          if (!grid.children.length) {
            status.textContent = "You're all caught up!";
          }
        } catch (error) {
          console.error("Pass error:", error);
          showToast(error.message || "Could not pass this profile.");
          actionButtons.forEach(item => item.disabled = false);
        }
      });

      likeButton.addEventListener("click", () =>
        runDiscoverLikeAction(likeButton, "send_amora_like", "Like")
      );
      superLikeButton.addEventListener("click", () =>
        runDiscoverLikeAction(superLikeButton, "send_amora_super_like", "Super Like")
      );
      priorityLikeButton?.addEventListener("click", () =>
        runDiscoverLikeAction(priorityLikeButton, "send_amora_priority_like", "Priority Like")
      );

      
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
    applyDiscoverFilters();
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

actions.append(passButton, likeButton, superLikeButton, blockButton, reportButton);
      if (priorityLikeButton) actions.append(priorityLikeButton);

      card.append(actions);
      grid.append(card);
    });
    updateDiscoverEntitlementUi();
    applyDiscoverFilters();

  } catch (error) {
    console.error("Discover error:", error);
    status.textContent = "Unable to load members. Please refresh.";
    showToast(error.message || "Discover could not load.");
  }
}

// DISCOVER SEARCH AND FILTERS
const discoverSearch = document.getElementById("discoverSearch");
const discoverLocation = document.getElementById("discoverLocation");
const discoverOnlineOnly = document.getElementById("discoverOnlineOnly");
const discoverVerifiedOnly = document.getElementById("discoverVerifiedOnly");
const discoverApplyFilters = document.getElementById("discoverApplyFilters");
const discoverAdvancedToggle = document.getElementById("discoverAdvancedToggle");
const discoverAgeRange = document.querySelector(".discover-range");
const discoverMaxAgeValue = document.getElementById("discoverMaxAgeValue");

function applyDiscoverFilters() {
  const grid = document.getElementById("profileGrid");
  const status = document.getElementById("discoverStatus");
  if (!grid || !status) return;

  const query = (discoverSearch?.value || "").trim().toLowerCase();
  const selectedGender = document.querySelector('input[name="discoverGender"]:checked')?.value || "any";
  const maxAge = Number(discoverAgeRange?.value || 40);
  const country = (discoverLocation?.value || "").trim().toLowerCase();
  const onlineOnly = !!discoverOnlineOnly?.checked;
  const verifiedOnly = !!discoverVerifiedOnly?.checked;
  const cards = [...grid.children];
  let shown = 0;

  cards.forEach(card => {
    const gender = card.dataset.gender || "";
    const age = Number(card.dataset.age);
    const genderMatch = selectedGender === "any" ||
      (selectedGender === "other" ? gender === "nonbinary" : gender === selectedGender);
    const ageMatch = maxAge >= 40 || (Number.isFinite(age) && age <= maxAge);
    const countryMatch = !country || (card.dataset.country || "").includes(country);
    const onlineMatch = !onlineOnly || card.dataset.online === "true";
    const verifiedMatch = !verifiedOnly || card.dataset.verified === "true";
    const searchMatch = !query || (card.dataset.searchText || "").includes(query);
    card.hidden = !(genderMatch && ageMatch && countryMatch && onlineMatch && verifiedMatch && searchMatch);
    if (!card.hidden) shown++;
  });

  if (!cards.length) {
    status.textContent = "No suitable members yet. Check your preferences or come back later.";
  } else if (!shown) {
    status.textContent = "No loaded members match these filters. Try widening them or refresh suggestions.";
  } else {
    status.textContent = `Showing ${shown} of ${cards.length} loaded members.`;
  }
}

discoverSearch?.addEventListener("input", applyDiscoverFilters);
discoverApplyFilters?.addEventListener("click", applyDiscoverFilters);
discoverLocation?.addEventListener("input", applyDiscoverFilters);
discoverOnlineOnly?.addEventListener("change", applyDiscoverFilters);
discoverVerifiedOnly?.addEventListener("change", applyDiscoverFilters);
document.querySelectorAll('input[name="discoverGender"]').forEach(input => {
  input.addEventListener("change", applyDiscoverFilters);
});
discoverAgeRange?.addEventListener("input", () => {
  if (discoverMaxAgeValue) {
    discoverMaxAgeValue.textContent = Number(discoverAgeRange.value) >= 40
      ? "40+"
      : "Up to " + discoverAgeRange.value;
  }
  applyDiscoverFilters();
});

discoverAdvancedToggle?.addEventListener("click", () => {
  document.getElementById("discoverFilters")?.scrollIntoView({behavior:"smooth",block:"start"});
});

document.getElementById("discoverUndoPass")?.addEventListener("click", async () => {
  const button = document.getElementById("discoverUndoPass");
  if (!supabase || !button) return;
  button.disabled = true;
  try {
    const { data, error } = await supabase.rpc("undo_last_amora_pass");
    if (error) throw error;
    if (data !== true) {
      discoverEntitlement.hasUndoablePass = false;
      updateDiscoverEntitlementUi();
      showToast("There is no recent pass available to undo.");
      return;
    }
    discoverEntitlement.dailyUndoUsed++;
    discoverEntitlement.hasUndoablePass = false;
    updateDiscoverEntitlementUi();
    showToast("Your last pass was undone.");
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (user) await loadDiscover(user);
  } catch (error) {
    showToast(error.message || "Could not undo your last pass.");
  } finally {
    updateDiscoverEntitlementUi();
  }
});

document.getElementById("discoverSeeMore")?.addEventListener("click", async () => {
  if (!supabase) return;
  const button = document.getElementById("discoverSeeMore");
  if (button) {
    button.disabled = true;
    button.textContent = "Refreshing…";
  }
  try {
    const { data: { user }, error } = await supabase.auth.getUser();
    if (error) throw error;
    if (!user) {
      navigate("login");
      return;
    }
    await loadDiscover(user);
  } catch (error) {
    showToast(error.message || "Could not refresh recommendations.");
  } finally {
    if (button) {
      button.disabled = false;
      button.textContent = "Refresh suggestions ↻";
    }
  }
});

// AMORA PROFILE SKIN SELECTION
async function loadProfileSkins(user) {
  if (!supabase) return;
  let currentPlan = "free";
  let selectedSkin = "classic-crown";
  let ownsObsidian = false;

  if (user) {
    const { data: subscriptions, error: subscriptionError } = await supabase.from("membership_subscriptions")
      .select("plan, current_period_start, current_period_end")
      .eq("user_id", user.id).eq("status", "active")
      .order("current_period_end", { ascending: false, nullsFirst: false });
    if (subscriptionError) throw subscriptionError;
    const now = Date.now();
    const activeSubscription = (subscriptions || []).find(subscription => {
      const startsAt = subscription.current_period_start
        ? Date.parse(subscription.current_period_start) : 0;
      const endsAt = subscription.current_period_end
        ? Date.parse(subscription.current_period_end) : Infinity;
      return startsAt <= now && endsAt > now;
    });
    currentPlan = activeSubscription?.plan || "free";

    const { data: selection } = await supabase.from("profile_skin_selections")
      .select("skin_id").eq("user_id", user.id).maybeSingle();
    selectedSkin = selection?.skin_id || selectedSkin;

    const { data: purchase, error: purchaseError } = await supabase.from("profile_skin_purchases")
      .select("id").eq("user_id", user.id).eq("skin_id", "obsidian-diamond")
      .eq("status", "successful").maybeSingle();
    if (purchaseError) console.warn("Skin purchase lookup:", purchaseError);
    ownsObsidian = !!purchase;

    // Keep an old premium selection from appearing active after its paid period ends.
    const planRanks = { free: 1, plus: 2, vip: 3, premium: 4 };
    const skinRequiredPlan = {
      "pink-hearts": "plus", "rose-dream": "plus", "love-glow": "plus",
      "neon-heart": "plus", "purple-galaxy": "plus", "velvet-bloom": "plus",
      "liquid-chrome": "plus", "aurora-glass": "plus",
      "royal-gold": "vip", "dark-queen": "vip", "golden-heart": "vip",
      "neon-crown": "vip", "fire-glow": "vip", "black-luxury": "vip",
      "rose-gold": "vip", "neon-pulse": "vip",
      "crystal-aura": "premium", "galaxy-dream": "premium", "fire-phoenix": "premium",
      "angel-wings": "premium", "diamond-royale": "premium", "aurora": "premium",
      "celestial": "premium"
    };
    if (selectedSkin === "obsidian-diamond" && !ownsObsidian) {
      selectedSkin = "classic-crown";
    } else if (
      selectedSkin !== "obsidian-diamond" &&
      (planRanks[currentPlan] || 1) < (planRanks[skinRequiredPlan[selectedSkin] || "free"] || 1)
    ) {
      selectedSkin = "classic-crown";
    }
  }

  const planRanks = { free: 1, plus: 2, vip: 3, premium: 4 };
  const skinRequiredPlan = {
    "classic-crown": "free", "modern-edge": "free", "star-glow": "free",
    "cherry-blossom": "free", "golden-star": "free", "ice-crystal": "free",
    "pink-hearts": "plus", "rose-dream": "plus", "love-glow": "plus",
    "neon-heart": "plus", "purple-galaxy": "plus", "velvet-bloom": "plus",
    "liquid-chrome": "plus", "aurora-glass": "plus",
    "royal-gold": "vip", "dark-queen": "vip", "golden-heart": "vip",
    "neon-crown": "vip", "fire-glow": "vip", "black-luxury": "vip",
    "rose-gold": "vip", "neon-pulse": "vip",
    "crystal-aura": "premium", "galaxy-dream": "premium", "fire-phoenix": "premium",
    "angel-wings": "premium", "diamond-royale": "premium", "aurora": "premium",
    "celestial": "premium"
  };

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
    const isObsidian = skinId === "obsidian-diamond";
    const requiredPlan = skinRequiredPlan[skinId] || "premium";
    const allowed = isObsidian
      ? ownsObsidian
      : (planRanks[currentPlan] || 1) >= (planRanks[requiredPlan] || 4);
    button.disabled = false;
    button.textContent = selectedSkin === skinId ? "Applied" :
      !user ? "Log in to continue" :
      isObsidian && !ownsObsidian ? "Buy once · KSh70" :
      allowed ? "Use this skin" : "Included with Premium";

    button.onclick = async () => {
      if (!user) {
        showToast("Please log in to continue.");
        navigate("login");
        return;
      }
      if (isObsidian && !ownsObsidian) {
        try {
          button.disabled = true;
          button.textContent = "Opening checkout…";
          await beginSkinCheckout("obsidian-diamond");
        } catch (error) {
          button.disabled = false;
          button.textContent = "Buy once · KSh70";
          showToast(error.message || "Could not start skin checkout.");
        }
        return;
      }
      if (!allowed) {
        showToast("This skin is included with Premium membership.");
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
function makeAdminCard(titleText, bodyText) {
  const card = document.createElement("article");
  card.className = "admin-card";
  const title = document.createElement("h3");
  title.textContent = titleText;
  const body = document.createElement("p");
  body.textContent = bodyText || "";
  card.append(title, body);
  return card;
}

async function loadAdminDashboard(user) {
  const nav = document.getElementById("adminNavLink");
  const accessMessage = document.getElementById("adminAccessMessage");
  if (!nav || !accessMessage || !supabase) return;
  nav.hidden = true;
  if (!user) {
    accessMessage.textContent = "Sign in with an authorized administrator or support account.";
    return;
  }

  const adminSections = document.querySelectorAll("#admin .admin-dashboard-grid > section");
  const overview = document.getElementById("adminOverview");
  const settingsPanel = document.querySelector(".admin-settings-panel");
  const staffPanel = document.querySelector(".admin-staff-panel");
  const setAdminOnlyVisible = visible => {
    if (overview) overview.hidden = !visible;
    if (settingsPanel) settingsPanel.hidden = !visible;
    if (staffPanel) staffPanel.hidden = !visible;
    adminSections.forEach(section => {
      section.hidden = !visible && !section.querySelector("#adminSupportList");
      if (visible) section.hidden = false;
    });
  };

  try {
    const { data: isAdmin, error: accessError } = await supabase.rpc("is_amora_admin");
    if (!accessError && isAdmin === true) {
      setAdminOnlyVisible(true);
      nav.hidden = false;
      nav.textContent = "Admin";
      const adminTitle = document.querySelector("#admin h1");
      if (adminTitle) adminTitle.textContent = "Amora Admin";
      accessMessage.textContent = "Administrator access verified.";
      await Promise.all([
        loadAdminOverview(),loadAdminMemberLookupAudit(),loadAdminReports(),loadAdminSocialContentReports(),loadAdminMoments(),loadAdminMomentComments(),
        loadAdminContentAudit(),loadAdminSocialContent(),loadAdminVerifications(),
        loadAdminRiskFlags(),loadAdminSupportTickets(),loadAdminActivity(),loadAdminStaffPermissions()
      ]);
      return;
    }

    const { data: scopes, error: staffError } = await supabase.rpc("get_amora_staff_access");
    if (staffError) throw staffError;
    const staffScopes = Array.isArray(scopes) ? scopes : [];
    const canSupport = staffScopes.includes("support");
    const canLookupMembers = staffScopes.includes("member_lookup");
    const canModerate = staffScopes.includes("moderation");
    const canVerify = staffScopes.includes("verification");
    if (canSupport || canLookupMembers || canModerate || canVerify) {
      setAdminOnlyVisible(false);
      const visiblePanelIds = [];
      if (canSupport) visiblePanelIds.push("adminSupportList");
      if (canLookupMembers) visiblePanelIds.push("adminMemberLookupResults");
      if (canModerate) visiblePanelIds.push(
        "adminReportsList","adminSocialContentReportsList","adminMomentsList","adminMomentCommentsList",
        "adminContentAuditList","adminSocialContentList","adminRiskList"
      );
      if (canVerify) visiblePanelIds.push("adminVerificationList");
      adminSections.forEach(section => {
        section.hidden = !visiblePanelIds.some(id => section.querySelector("#" + id));
      });
      nav.hidden = false;
      const scopeLabels = [
        canSupport ? "Support" : null,
        canLookupMembers ? "Member lookup" : null,
        canModerate ? "Moderation" : null,
        canVerify ? "Verification" : null
      ].filter(Boolean);
      nav.textContent = "Staff";
      const adminTitle = document.querySelector("#admin h1");
      if (adminTitle) adminTitle.textContent = "Staff workspace";
      accessMessage.textContent = "Scoped staff access verified: " + scopeLabels.join(", ") +
        ". Only the panels granted to your account are available.";
      const tasks = [];
      if (canSupport) tasks.push(loadAdminSupportTickets());
      if (canLookupMembers) {
        const memberLookupPanel = document.getElementById("adminMemberLookupPanel");
        if (memberLookupPanel) memberLookupPanel.hidden = false;
      }
      if (canModerate) tasks.push(
        loadAdminReports(),loadAdminSocialContentReports(),loadAdminMoments(),loadAdminMomentComments(),
        loadAdminContentAudit(),loadAdminSocialContent(),loadAdminRiskFlags()
      );
      if (canVerify) tasks.push(loadAdminVerifications());
      await Promise.all(tasks);
      return;
    }

    setAdminOnlyVisible(false);
    accessMessage.textContent = "Administrator or support access is not enabled for this account.";
  } catch (error) {
    setAdminOnlyVisible(false);
    console.warn("Admin/staff access check failed:", error);
    accessMessage.textContent = "Admin tools are unavailable until the access migration is installed and your account is authorized.";
  }
}

async function loadAdminMemberLookupAudit() {
  const box = document.getElementById("adminMemberLookupAuditList");
  if (!box) return;
  box.replaceChildren();
  try {
    const { data, error } = await supabase.rpc("admin_list_member_lookup_audit", { p_limit: 100 });
    if (error) throw error;
    if (!data?.length) {
      box.textContent = "No member lookup activity has been recorded.";
      return;
    }
    data.forEach(entry => {
      const card = makeAdminCard(
        entry.member_display_name || entry.member_username || "Deleted or anonymized member",
        "Accessed by: " + (entry.actor_username || "Deleted staff account") +
        " · " + new Date(entry.created_at).toLocaleString()
      );
      const reason = document.createElement("p");
      reason.textContent = "Reason: " + entry.reason;
      card.append(reason);
      box.append(card);
    });
  } catch (error) {
    box.textContent = "Member lookup audit is temporarily unavailable.";
    console.warn("Member lookup audit error:", error);
  }
}

async function loadAdminMemberLookup(query) {
  const results = document.getElementById("adminMemberLookupResults");
  if (!results || !supabase) return;
  results.replaceChildren();
  const normalizedQuery = String(query || "").trim();
  if (normalizedQuery.length < 2 || normalizedQuery.length > 50) {
    results.textContent = "Enter between 2 and 50 characters.";
    return;
  }
  const loading = document.createElement("p");
  loading.className = "muted";
  loading.textContent = "Searching members…";
  results.append(loading);
  try {
    const { data, error } = await supabase.rpc("admin_search_members", {
      p_query: normalizedQuery,
      p_reason: document.getElementById("adminMemberLookupReason")?.value.trim() || "",
      p_limit: 25
    });
    if (error) throw error;
    results.replaceChildren();
    if (!data?.length) {
      results.textContent = "No matching members found.";
      return;
    }
    data.forEach(member => {
      const card = makeAdminCard(
        member.display_name || member.username || "Amora member",
        "@" + member.username + " · Joined " + new Date(member.created_at).toLocaleDateString()
      );
      const visibility = document.createElement("small");
      visibility.textContent = "Visibility: " + member.visibility +
        " · Discoverable: " + (member.is_discoverable ? "Yes" : "No");
      card.append(visibility);
      results.append(card);
    });
  } catch (error) {
    results.replaceChildren();
    const message = document.createElement("p");
    message.className = "muted";
    message.textContent = error.message || "Member lookup is unavailable.";
    results.append(message);
  }
}

document.getElementById("adminMemberLookupForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const query = document.getElementById("adminMemberLookupQuery")?.value || "";
  await loadAdminMemberLookup(query);
});

async function loadAdminOverview() {
  const box = document.getElementById("adminOverview");
  if (!box) return;
  try {
    const [payments, settings] = await Promise.all([
      supabase.rpc("admin_get_payment_overview"),
      supabase.rpc("admin_get_global_settings")
    ]);
    if (payments.error) throw payments.error;
    if (settings.error) throw settings.error;
    box.replaceChildren();
    const heading = document.createElement("h2");
    heading.textContent = "Platform overview";
    box.append(heading);

    const paymentData = payments.data || {};
    const summaryGrid = document.createElement("div");
    summaryGrid.className = "admin-payment-summary";
    const summaryItems = [
      ["All-time received", "KSh " + Number(paymentData.all_time_successful_kes || 0).toLocaleString()],
      ["Received this month", "KSh " + Number(paymentData.month_successful_kes || 0).toLocaleString()],
      ["Successful", Number(paymentData.successful_count || 0).toLocaleString()],
      ["Pending", Number(paymentData.pending_count || 0).toLocaleString()],
      ["Failed", Number(paymentData.failed_count || 0).toLocaleString()],
      ["Refunded", Number(paymentData.refunded_count || 0).toLocaleString()],
      ["Captured, not applied", Number(paymentData.captured_unapplied_count || 0).toLocaleString()],
      ["Paid skin purchases", Number(paymentData.skin_successful_count || 0).toLocaleString()],
      ["Skin revenue", "KSh " + Number(paymentData.skin_successful_kes || 0).toLocaleString()]
    ];
    summaryItems.forEach(([label,value]) => {
      const tile = document.createElement("article");
      tile.className = "admin-payment-stat";
      const caption = document.createElement("small");
      caption.textContent = label;
      const strong = document.createElement("strong");
      strong.textContent = value;
      tile.append(caption,strong);
      summaryGrid.append(tile);
    });
    box.append(summaryGrid);

    const paymentsHeading = document.createElement("h3");
    paymentsHeading.textContent = "Membership payment history";
    const filterRow = document.createElement("div");
    filterRow.className = "admin-payment-filters";
    const searchInput = document.createElement("input");
    searchInput.type = "search";
    searchInput.id = "adminPaymentSearch";
    searchInput.placeholder = "Search reference, member or plan";
    searchInput.setAttribute("aria-label", "Search payments");
    const statusFilter = document.createElement("select");
    statusFilter.id = "adminPaymentStatusFilter";
    statusFilter.setAttribute("aria-label", "Filter payments by status");
    [["all","All statuses"],["successful","Successful"],["pending","Pending"],["failed","Failed"],["refunded","Refunded"],["captured_unapplied","Captured, not applied"]].forEach(([value,label]) => {
      const option = document.createElement("option");
      option.value = value;
      option.textContent = label;
      statusFilter.append(option);
    });
    filterRow.append(searchInput,statusFilter);

    const tableWrap = document.createElement("div");
    tableWrap.className = "admin-payment-table-wrap";
    const table = document.createElement("table");
    table.className = "admin-payment-table";
    const thead = document.createElement("thead");
    const headerRow = document.createElement("tr");
    ["Date","Member","Plan","Amount","Status","Reference"].forEach(label => {
      const th = document.createElement("th");
      th.scope = "col";
      th.textContent = label;
      headerRow.append(th);
    });
    thead.append(headerRow);
    const tbody = document.createElement("tbody");
    tbody.id = "adminPaymentsTableBody";
    table.append(thead,tbody);
    tableWrap.append(table);

    const pagination = document.createElement("div");
    pagination.className = "admin-payment-pagination";
    const previousButton = document.createElement("button");
    previousButton.type = "button";
    previousButton.className = "btn secondary";
    previousButton.textContent = "Previous";
    const pageStatus = document.createElement("small");
    pageStatus.setAttribute("aria-live","polite");
    const nextButton = document.createElement("button");
    nextButton.type = "button";
    nextButton.className = "btn secondary";
    nextButton.textContent = "Next";
    pagination.append(previousButton,pageStatus,nextButton);

    let paymentPage = 0;
    let paymentTotal = 0;
    let paymentRequestId = 0;
    let paymentSearchTimer = null;
    const paymentPageSize = 25;

    async function loadPaymentRows() {
      const requestId = ++paymentRequestId;
      previousButton.disabled = true;
      nextButton.disabled = true;
      pageStatus.textContent = "Loading payments…";
      const { data: result, error: listError } = await supabase.rpc("admin_list_membership_payments", {
        p_status: statusFilter.value,
        p_search: searchInput.value.trim(),
        p_limit: paymentPageSize,
        p_offset: paymentPage * paymentPageSize
      });
      if (requestId !== paymentRequestId) return;
      if (listError) {
        tbody.replaceChildren();
        const row = document.createElement("tr");
        const cell = document.createElement("td");
        cell.colSpan = 6;
        cell.textContent = "Payment history is temporarily unavailable.";
        row.append(cell);
        tbody.append(row);
        pageStatus.textContent = "Could not load payment history.";
        console.warn("Admin payment history error:", listError);
        return;
      }

      const payments = Array.isArray(result?.payments) ? result.payments : [];
      paymentTotal = Number(result?.total_count || 0);
      tbody.replaceChildren();
      if (!payments.length) {
        const row = document.createElement("tr");
        const cell = document.createElement("td");
        cell.colSpan = 6;
        cell.textContent = "No payments match these filters.";
        row.append(cell);
        tbody.append(row);
      } else {
        payments.forEach(payment => {
          const row = document.createElement("tr");
          const cells = [
            payment.created_at ? new Date(payment.created_at).toLocaleString() : "—",
            payment.member_label || "Deleted member",
            String(payment.plan || "—").toUpperCase(),
            "KSh " + Number(payment.amount_kes || 0).toLocaleString(),
            String(payment.status || "unknown").replaceAll("_"," "),
            payment.reference || "—"
          ];
          cells.forEach((value,index) => {
            const cell = document.createElement("td");
            cell.textContent = value;
            if (index === 5) cell.className = "admin-payment-reference";
            row.append(cell);
          });
          tbody.append(row);
        });
      }
      const first = paymentTotal ? paymentPage * paymentPageSize + 1 : 0;
      const last = Math.min((paymentPage + 1) * paymentPageSize, paymentTotal);
      pageStatus.textContent = paymentTotal ? `Showing ${first}–${last} of ${paymentTotal}` : "No payments";
      previousButton.disabled = paymentPage === 0;
      nextButton.disabled = (paymentPage + 1) * paymentPageSize >= paymentTotal;
    }

    previousButton.addEventListener("click", async () => {
      if (paymentPage <= 0) return;
      paymentPage--;
      await loadPaymentRows();
    });
    nextButton.addEventListener("click", async () => {
      if ((paymentPage + 1) * paymentPageSize >= paymentTotal) return;
      paymentPage++;
      await loadPaymentRows();
    });
    searchInput.addEventListener("input", () => {
      if (paymentSearchTimer) clearTimeout(paymentSearchTimer);
      paymentSearchTimer = setTimeout(() => {
        paymentPage = 0;
        loadPaymentRows();
      }, 300);
    });
    statusFilter.addEventListener("change", () => {
      paymentPage = 0;
      loadPaymentRows();
    });
    box.append(paymentsHeading,filterRow,tableWrap,pagination);
    await loadPaymentRows();

    const values = settings.data || {};
    const settingInputs = {
      discover_enabled: "adminDiscoverEnabled",
      moments_enabled: "adminMomentsEnabled",
      communities_enabled: "adminCommunitiesEnabled",
      group_dates_enabled: "adminGroupDatesEnabled",
      events_enabled: "adminEventsEnabled",
      music_enabled: "adminMusicEnabled",
      premium_memberships_enabled: "adminPremiumEnabled",
      maintenance_mode: "adminMaintenanceMode"
    };
    Object.entries(settingInputs).forEach(([key,id]) => {
      const input = document.getElementById(id);
      if (input) input.checked = key === "maintenance_mode" ? values[key] === true : values[key] !== false;
    });
  } catch (error) {
    box.textContent = "Platform overview is temporarily unavailable.";
    console.warn("Admin overview error:", error);
  }
}

async function loadAdminReports() {
  const box = document.getElementById("adminReportsList");
  if (!box) return;
  box.replaceChildren();

  const filters = document.createElement("div");
  filters.className = "admin-payment-filters";
  const search = document.createElement("input");
  search.type = "search";
  search.placeholder = "Search member, reporter, reason or report details";
  search.setAttribute("aria-label", "Search member reports");
  const status = document.createElement("select");
  status.setAttribute("aria-label", "Filter reports by status");
  [["all","All open reports"],["pending","Pending"],["reviewing","Reviewing"]].forEach(([value,label]) => {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    status.append(option);
  });
  filters.append(search,status);

  const results = document.createElement("div");
  results.className = "admin-report-results";
  const pagination = document.createElement("div");
  pagination.className = "admin-payment-pagination";
  const previousButton = document.createElement("button");
  previousButton.type = "button";
  previousButton.className = "btn secondary";
  previousButton.textContent = "Previous";
  const pageStatus = document.createElement("small");
  pageStatus.setAttribute("aria-live","polite");
  const nextButton = document.createElement("button");
  nextButton.type = "button";
  nextButton.className = "btn secondary";
  nextButton.textContent = "Next";
  pagination.append(previousButton,pageStatus,nextButton);
  box.append(filters,results,pagination);

  let page = 0;
  let total = 0;
  let requestId = 0;
  let searchTimer = null;
  const pageSize = 25;

  async function loadPage() {
    const currentRequest = ++requestId;
    previousButton.disabled = true;
    nextButton.disabled = true;
    pageStatus.textContent = "Loading reports…";
    const { data, error } = await supabase.rpc("admin_list_member_reports_page", {
      p_status: status.value,
      p_search: search.value.trim(),
      p_limit: pageSize,
      p_offset: page * pageSize
    });
    if (currentRequest !== requestId) return;
    if (error) {
      results.textContent = "Member reports are temporarily unavailable.";
      pageStatus.textContent = "Could not load reports.";
      console.warn("Admin reports error:", error);
      return;
    }

    const reports = Array.isArray(data?.reports) ? data.reports : [];
    total = Number(data?.total_count || 0);
    results.replaceChildren();
    if (!reports.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.textContent = total ? "No reports on this page." : "No reports match these filters.";
      results.append(empty);
    }

    reports.forEach(report => {
      const relationshipContext = [
        report.has_match_context ? "Existing match" : "No recorded match",
        report.has_block_context ? "Block exists" : "No recorded block"
      ].join(" · ");
      const card = makeAdminCard(report.reported_display_name || report.reported_username || "Anonymized report",
        "Reported by: " + (report.reporter_display_name || report.reporter_username || "Anonymized member") +
        " · Reason: " + report.reason + " · Status: " + report.status +
        " · Context: " + relationshipContext);
      if (report.details) {
        const details = document.createElement("p");
        details.textContent = report.details;
        card.append(details);
      }
      const note = document.createElement("textarea");
      note.maxLength = 500;
      note.placeholder = "Internal review note (optional)";
      const actions = document.createElement("div");
      actions.className = "admin-actions";
      [["reviewing","Mark reviewing"],["resolved","Resolve"],["dismissed","Dismiss"]].forEach(([nextStatus,label]) => {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "btn secondary";
        button.textContent = label;
        button.addEventListener("click", async () => {
          button.disabled = true;
          try {
            const { error: reviewError } = await supabase.rpc("admin_review_member_report", {
              p_report_id: report.report_id,
              p_status: nextStatus,
              p_review_note: note.value.trim() || null
            });
            if (reviewError) throw reviewError;
            showToast("Report status updated.");
            await loadPage();
          } catch (error) {
            showToast(error.message || "Could not update the report.");
            button.disabled = false;
          }
        });
        actions.append(button);
      });
      card.append(note,actions);
      results.append(card);
    });

    const first = total ? page * pageSize + 1 : 0;
    const last = Math.min((page + 1) * pageSize,total);
    pageStatus.textContent = total ? `Showing ${first}–${last} of ${total}` : "No open reports";
    previousButton.disabled = page === 0;
    nextButton.disabled = (page + 1) * pageSize >= total;
  }

  previousButton.addEventListener("click", async () => {
    if (page <= 0) return;
    page--;
    await loadPage();
  });
  nextButton.addEventListener("click", async () => {
    if ((page + 1) * pageSize >= total) return;
    page++;
    await loadPage();
  });
  search.addEventListener("input", () => {
    if (searchTimer) clearTimeout(searchTimer);
    searchTimer = setTimeout(() => { page = 0; loadPage(); }, 300);
  });
  status.addEventListener("change", () => { page = 0; loadPage(); });
  await loadPage();
}

async function loadAdminSocialContentReports() {
  const box = document.getElementById("adminSocialContentReportsList");
  if (!box) return;
  box.replaceChildren();
  try {
    const { data, error } = await supabase.rpc("admin_list_social_content_reports");
    if (error) throw error;
    if (!data?.length) {
      box.textContent = "No social content reports are waiting for review.";
      return;
    }
    data.forEach(report => {
      const subject = report.subject_label || report.subject_type.replaceAll("_"," ") + " · " + report.subject_id;
      const card = makeAdminCard(subject,
        report.subject_type.replaceAll("_"," ") +
        " · Reported by: " + (report.reporter_display_name || report.reporter_username || "Anonymized member") +
        " · Content owner: " + (report.reported_display_name || report.reported_username || "Unknown or deleted") +
        " · Reason: " + report.reason + " · Status: " + report.status);
      if (report.details) {
        const details = document.createElement("p");
        details.textContent = report.details;
        card.append(details);
      }
      const note = document.createElement("textarea");
      note.maxLength = 500;
      note.placeholder = "Internal moderation note (optional)";
      const actions = document.createElement("div");
      actions.className = "admin-actions";
      [["reviewing","Mark reviewing"],["resolved","Resolve"],["dismissed","Dismiss"]].forEach(([status,label]) => {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "btn secondary";
        button.textContent = label;
        button.addEventListener("click", async () => {
          button.disabled = true;
          try {
            const { error: reviewError } = await supabase.rpc("admin_review_social_content_report", {
              p_report_id: report.report_id,
              p_status: status,
              p_review_note: note.value.trim() || null
            });
            if (reviewError) throw reviewError;
            showToast("Content report updated.");
            await loadAdminSocialContentReports();
          } catch (error) {
            showToast(error.message || "Could not update this content report.");
            button.disabled = false;
          }
        });
        actions.append(button);
      });
      card.append(note,actions);
      box.append(card);
    });
  } catch (error) {
    box.textContent = "Social content reports are temporarily unavailable.";
    console.warn("Social content reports error:", error);
  }
}

async function loadAdminMoments() {
  const box = document.getElementById("adminMomentsList");
  if (!box) return;
  box.replaceChildren();
  try {
    const { data, error } = await supabase.rpc("admin_list_pending_moments");
    if (error) throw error;
    if (!data?.length) { box.textContent = "No Moments are waiting for moderation."; return; }
    for (const moment of data) {
      const card = makeAdminCard(moment.display_name || moment.username || "Member Moment",
        new Date(moment.created_at).toLocaleString() + " · " + moment.media_type);
      if (moment.caption) {
        const caption = document.createElement("p");
        caption.textContent = moment.caption;
        card.append(caption);
      }
      const { data: signed, error: signedError } = await supabase.storage
        .from("moments")
        .createSignedUrl(moment.media_path, 90);
      if (!signedError && signed?.signedUrl) {
        if (moment.media_type === "video") {
          const video = document.createElement("video");
          video.src = signed.signedUrl;
          video.controls = true;
          video.playsInline = true;
          video.className = "admin-verification-image";
          card.append(video);
        } else {
          const image = document.createElement("img");
          image.src = signed.signedUrl;
          image.alt = "Pending Moment media";
          image.className = "admin-verification-image";
          card.append(image);
        }
      }
      const note = document.createElement("textarea");
      note.maxLength = 500;
      note.placeholder = "Moderation note (optional)";
      const actions = document.createElement("div");
      actions.className = "admin-actions";
      [["approved","Approve"],["rejected","Reject"]].forEach(([decision,label]) => {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "btn secondary";
        button.textContent = label;
        button.addEventListener("click", async () => {
          button.disabled = true;
          try {
            const { error } = await supabase.rpc("admin_review_moment", {
              p_moment_id: moment.moment_id,
              p_decision: decision,
              p_review_note: note.value.trim() || null
            });
            if (error) throw error;
            await Promise.all([loadAdminMoments(),loadAdminContentAudit()]);
          } catch (error) {
            showToast(error.message || "Could not moderate Moment.");
            button.disabled = false;
          }
        });
        actions.append(button);
      });
      card.append(note,actions);
      box.append(card);
    }
  } catch (error) {
    box.textContent = "Moment moderation is temporarily unavailable.";
    console.warn("Admin Moment queue error:",error);
  }
}

async function loadAdminMomentComments() {
  const box = document.getElementById("adminMomentCommentsList");
  if (!box) return;
  box.replaceChildren();
  try {
    const { data, error } = await supabase.rpc("admin_list_pending_moment_comments");
    if (error) throw error;
    if (!data?.length) { box.textContent = "No Moment comments are waiting for moderation."; return; }
    data.forEach(comment => {
      const card = makeAdminCard(comment.display_name || comment.username || "Member comment",
        "On Moment: " + (comment.moment_caption || "Moment") + " · " + new Date(comment.created_at).toLocaleString());
      const body = document.createElement("p");
      body.textContent = comment.content;
      const note = document.createElement("textarea");
      note.maxLength = 500;
      note.placeholder = "Moderation note (optional)";
      const actions = document.createElement("div");
      actions.className = "admin-actions";
      [["approved","Approve"],["rejected","Reject"]].forEach(([decision,label]) => {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "btn secondary";
        button.textContent = label;
        button.addEventListener("click", async () => {
          button.disabled = true;
          try {
            const { error } = await supabase.rpc("admin_review_moment_comment", {
              p_comment_id: comment.comment_id,
              p_decision: decision,
              p_review_note: note.value.trim() || null
            });
            if (error) throw error;
            await Promise.all([loadAdminMomentComments(),loadAdminContentAudit()]);
          } catch (error) {
            showToast(error.message || "Could not moderate Moment comment.");
            button.disabled = false;
          }
        });
        actions.append(button);
      });
      card.append(body,note,actions);
      box.append(card);
    });
  } catch (error) {
    box.textContent = "Moment comment moderation is temporarily unavailable.";
    console.warn("Admin Moment comment queue error:",error);
  }
}

async function loadAdminSocialContent() {
  const box = document.getElementById("adminSocialContentList");
  if (!box) return;
  box.replaceChildren();
  try {
    const { data, error } = await supabase.rpc("admin_list_pending_social_content");
    if (error) throw error;
    if (!data?.length) { box.textContent = "No community posts, events or music shares are waiting for review."; return; }
    data.forEach(item => {
      const card = makeAdminCard(item.title || item.content_type, 
        item.content_type.replace("_"," ") + " · " + (item.display_name || item.username || "Member") +
        " · " + new Date(item.created_at).toLocaleString());
      const body = document.createElement("p");
      body.textContent = item.body || "";
      const note = document.createElement("textarea");
      note.maxLength = 500;
      note.placeholder = "Moderation note (optional)";
      const actions = document.createElement("div");
      actions.className = "admin-actions";
      [["approved","Approve"],["rejected","Reject"]].forEach(([decision,label]) => {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "btn secondary";
        button.textContent = label;
        button.addEventListener("click", async () => {
          button.disabled = true;
          try {
            const { error } = await supabase.rpc("admin_review_social_content", {
              p_content_type: item.content_type,
              p_content_id: item.content_id,
              p_decision: decision,
              p_review_note: note.value.trim() || null
            });
            if (error) throw error;
            await Promise.all([loadAdminSocialContent(),loadAdminContentAudit()]);
          } catch (error) {
            showToast(error.message || "Could not moderate social content.");
            button.disabled = false;
          }
        });
        actions.append(button);
      });
      card.append(body,note,actions);
      box.append(card);
    });
  } catch (error) {
    box.textContent = "Social content moderation is temporarily unavailable.";
    console.warn("Admin social moderation error:",error);
  }
}

async function loadAdminContentAudit() {
  const box = document.getElementById("adminContentAuditList");
  if (!box) return;
  box.replaceChildren();
  try {
    const { data, error } = await supabase.rpc("admin_list_content_moderation_audit", { p_limit: 50 });
    if (error) throw error;
    if (!data?.length) { box.textContent = "No content moderation actions recorded."; return; }
    data.forEach(entry => {
      const item = document.createElement("p");
      item.className = "admin-activity-item";
      item.textContent = entry.content_type + " · " + entry.new_status + " · " +
        new Date(entry.created_at).toLocaleString() + (entry.review_note ? " · " + entry.review_note : "");
      box.append(item);
    });
  } catch (error) {
    box.textContent = "Content moderation audit is temporarily unavailable.";
    console.warn("Admin content audit error:",error);
  }
}

async function loadAdminVerifications() {
  const box = document.getElementById("adminVerificationList");
  if (!box) return;
  box.replaceChildren();
  try {
    const { data, error } = await supabase.rpc("admin_list_verification_requests");
    if (error) throw error;
    if (!data?.length) { box.textContent = "No identity requests are waiting for review."; return; }
    for (const request of data) {
      const card = makeAdminCard(request.member_display_name || request.member_username || "Member verification",
        "Submitted: " + new Date(request.submitted_at).toLocaleString());
      const { data: signed, error: signedError } = await supabase.storage
        .from("verification-selfies")
        .createSignedUrl(request.selfie_path, 90);
      if (!signedError && signed?.signedUrl) {
        const image = document.createElement("img");
        image.className = "admin-verification-image";
        image.src = signed.signedUrl;
        image.alt = "Private verification selfie";
        image.loading = "lazy";
        card.append(image);
      } else {
        const unavailable = document.createElement("p");
        unavailable.textContent = "Private selfie could not be loaded.";
        card.append(unavailable);
      }
      const note = document.createElement("textarea");
      note.maxLength = 500;
      note.placeholder = "Review note (optional)";
      const actions = document.createElement("div");
      actions.className = "admin-actions";
      [["approved","Approve"],["rejected","Reject"]].forEach(([decision,label]) => {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "btn secondary";
        button.textContent = label;
        button.addEventListener("click", async () => {
          button.disabled = true;
          try {
            const { error } = await supabase.rpc("admin_review_verification_request", {
              p_request_id: request.request_id,
              p_decision: decision,
              p_review_note: note.value.trim() || null
            });
            if (error) throw error;
            await loadAdminVerifications();
          } catch (error) {
            showToast(error.message || "Could not update verification.");
            button.disabled = false;
          }
        });
        actions.append(button);
      });
      card.append(note, actions);
      box.append(card);
    }
  } catch (error) {
    box.textContent = "Identity verification is temporarily unavailable.";
    console.warn("Admin verification error:", error);
  }
}

async function loadAdminRiskFlags() {
  const box = document.getElementById("adminRiskList");
  if (!box) return;
  box.replaceChildren();
  try {
    const { data, error } = await supabase.rpc("admin_list_risk_flags");
    if (error) throw error;
    if (!data?.length) { box.textContent = "No open risk signals."; return; }
    data.forEach(flag => {
      const card = makeAdminCard(flag.display_name || flag.username || "Member risk signal",
        flag.severity + " · " + flag.signal_label + " · Reports: " + flag.report_count);
      const summary = document.createElement("p");
      summary.textContent = flag.signal_summary || "";
      const note = document.createElement("textarea");
      note.maxLength = 500;
      note.placeholder = "Review note (optional)";
      const actions = document.createElement("div");
      actions.className = "admin-actions";
      [["reviewed","Mark reviewed"],["action_required","Action required"]].forEach(([decision,label]) => {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "btn secondary";
        button.textContent = label;
        button.addEventListener("click", async () => {
          button.disabled = true;
          try {
            const { error } = await supabase.rpc("admin_review_risk_flag", {
              p_flag_id: flag.flag_id,
              p_decision: decision,
              p_review_note: note.value.trim() || null
            });
            if (error) throw error;
            await loadAdminRiskFlags();
          } catch (error) {
            showToast(error.message || "Could not update risk signal.");
            button.disabled = false;
          }
        });
        actions.append(button);
      });
      card.append(summary, note, actions);
      box.append(card);
    });
  } catch (error) {
    box.textContent = "Risk signals are temporarily unavailable.";
    console.warn("Admin risk flags error:", error);
  }
}

async function loadAdminSupportTickets() {
  const box = document.getElementById("adminSupportList");
  if (!box) return;
  box.replaceChildren();

  const filters = document.createElement("div");
  filters.className = "admin-payment-filters";
  const search = document.createElement("input");
  search.type = "search";
  search.placeholder = "Search subject, member, category or message";
  search.setAttribute("aria-label","Search support tickets");
  const statusFilter = document.createElement("select");
  statusFilter.setAttribute("aria-label","Filter support tickets by status");
  [["all","All statuses"],["open","Open"],["in_progress","In progress"],["resolved","Resolved"],["closed","Closed"]].forEach(([value,label]) => {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    statusFilter.append(option);
  });
  filters.append(search,statusFilter);

  const results = document.createElement("div");
  results.className = "admin-support-results";
  const pagination = document.createElement("div");
  pagination.className = "admin-payment-pagination";
  const previousButton = document.createElement("button");
  previousButton.type = "button";
  previousButton.className = "btn secondary";
  previousButton.textContent = "Previous";
  const pageStatus = document.createElement("small");
  pageStatus.setAttribute("aria-live","polite");
  const nextButton = document.createElement("button");
  nextButton.type = "button";
  nextButton.className = "btn secondary";
  nextButton.textContent = "Next";
  pagination.append(previousButton,pageStatus,nextButton);
  box.append(filters,results,pagination);

  let page = 0;
  let total = 0;
  let requestId = 0;
  let searchTimer = null;
  const pageSize = 25;

  async function loadPage() {
    const currentRequest = ++requestId;
    previousButton.disabled = true;
    nextButton.disabled = true;
    pageStatus.textContent = "Loading support tickets…";
    const { data, error } = await supabase.rpc("admin_list_support_tickets_page", {
      p_status: statusFilter.value,
      p_search: search.value.trim(),
      p_limit: pageSize,
      p_offset: page * pageSize
    });
    if (currentRequest !== requestId) return;
    if (error) {
      results.textContent = "Support tickets are temporarily unavailable.";
      pageStatus.textContent = "Could not load support tickets.";
      console.warn("Admin support error:",error);
      return;
    }
    const tickets = Array.isArray(data?.tickets) ? data.tickets : [];
    total = Number(data?.total_count || 0);
    results.replaceChildren();
    if (!tickets.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.textContent = total ? "No tickets on this page." : "No tickets match these filters.";
      results.append(empty);
    }

    tickets.forEach(ticket => {
      const card = makeAdminCard(ticket.subject, ticket.category + " · " + ticket.ticket_status +
        " · " + (ticket.member_display_name || ticket.member_username || "Member"));
      const message = document.createElement("p");
      message.textContent = ticket.message;
      const reply = document.createElement("textarea");
      reply.maxLength = 3000;
      reply.placeholder = "Write a reply (2–3,000 characters)";
      const status = document.createElement("select");
      ["open","in_progress","resolved","closed"].forEach(value => {
        const option = document.createElement("option");
        option.value = value;
        option.textContent = value.replace("_"," ");
        option.selected = value === ticket.ticket_status;
        status.append(option);
      });
      const button = document.createElement("button");
      button.type = "button";
      button.className = "btn secondary";
      button.textContent = "Send reply";
      button.addEventListener("click", async () => {
        button.disabled = true;
        try {
          const { error: replyError } = await supabase.rpc("admin_reply_support_ticket", {
            p_ticket_id: ticket.ticket_id,
            p_reply: reply.value.trim(),
            p_status: status.value
          });
          if (replyError) throw replyError;
          showToast("Support reply saved.");
          await loadPage();
        } catch (error) {
          showToast(error.message || "Could not send support reply.");
          button.disabled = false;
        }
      });
      card.append(message);
      if (ticket.staff_reply) {
        const existingReply = document.createElement("p");
        existingReply.textContent = "Previous reply: " + ticket.staff_reply;
        card.append(existingReply);
      }
      card.append(reply,status,button);
      results.append(card);
    });

    const first = total ? page * pageSize + 1 : 0;
    const last = Math.min((page + 1) * pageSize,total);
    pageStatus.textContent = total ? `Showing ${first}–${last} of ${total}` : "No support tickets";
    previousButton.disabled = page === 0;
    nextButton.disabled = (page + 1) * pageSize >= total;
  }

  previousButton.addEventListener("click", async () => {
    if (page <= 0) return;
    page--;
    await loadPage();
  });
  nextButton.addEventListener("click", async () => {
    if ((page + 1) * pageSize >= total) return;
    page++;
    await loadPage();
  });
  search.addEventListener("input", () => {
    if (searchTimer) clearTimeout(searchTimer);
    searchTimer = setTimeout(() => { page = 0; loadPage(); },300);
  });
  statusFilter.addEventListener("change", () => { page = 0; loadPage(); });
  await loadPage();
}

async function loadAdminStaffPermissions() {
  const list = document.getElementById("adminStaffList");
  const audit = document.getElementById("adminStaffAuditList");
  if (!list || !audit) return;
  list.replaceChildren();
  audit.replaceChildren();
  try {
    const [staffResult, auditResult] = await Promise.all([
      supabase.rpc("admin_list_staff_permissions"),
      supabase.rpc("admin_list_staff_permission_audit", { p_limit: 50 })
    ]);
    if (staffResult.error) throw staffResult.error;
    if (auditResult.error) throw auditResult.error;
    if (!staffResult.data?.length) {
      list.textContent = "No staff accounts have been granted access.";
    } else {
      staffResult.data.forEach(staff => {
        const card = makeAdminCard(staff.user_id, staff.role + " · " + (staff.permissions || []).join(", "));
        const revoke = document.createElement("button");
        revoke.type = "button";
        revoke.className = "btn secondary";
        revoke.textContent = "Revoke staff access";
        revoke.addEventListener("click", async () => {
          revoke.disabled = true;
          try {
            const { error } = await supabase.rpc("admin_revoke_staff_permissions", { p_user_id: staff.user_id });
            if (error) throw error;
            await loadAdminStaffPermissions();
            showToast("Staff access revoked.");
          } catch (error) {
            showToast(error.message || "Could not revoke staff access.");
            revoke.disabled = false;
          }
        });
        card.append(revoke);
        list.append(card);
      });
    }
    const heading = document.createElement("h3");
    heading.textContent = "Staff permission audit";
    audit.append(heading);
    if (!auditResult.data?.length) {
      const empty = document.createElement("p");
      empty.textContent = "No staff permission changes recorded.";
      audit.append(empty);
    } else {
      auditResult.data.forEach(entry => {
        const item = document.createElement("p");
        item.className = "admin-activity-item";
        item.textContent = entry.action + " · " + entry.role + " · " + entry.target_user_id +
          " · " + new Date(entry.created_at).toLocaleString();
        audit.append(item);
      });
    }
  } catch (error) {
    list.textContent = "Staff permission records are temporarily unavailable.";
    console.warn("Admin staff permissions error:", error);
  }
}

const adminSettingsForm = document.getElementById("adminSettingsForm");
adminSettingsForm?.addEventListener("submit", async event => {
  event.preventDefault();
  const button = adminSettingsForm.querySelector('button[type="submit"]');
  const settings = {
    discover_enabled: document.getElementById("adminDiscoverEnabled").checked,
    moments_enabled: document.getElementById("adminMomentsEnabled").checked,
    communities_enabled: document.getElementById("adminCommunitiesEnabled").checked,
    group_dates_enabled: document.getElementById("adminGroupDatesEnabled").checked,
    events_enabled: document.getElementById("adminEventsEnabled").checked,
    music_enabled: document.getElementById("adminMusicEnabled").checked,
    premium_memberships_enabled: document.getElementById("adminPremiumEnabled").checked,
    maintenance_mode: document.getElementById("adminMaintenanceMode").checked
  };
  if (settings.maintenance_mode && !window.confirm("Enable maintenance mode for members? Admin access will remain available.")) return;
  if (button) button.disabled = true;
  try {
    const { error } = await supabase.rpc("admin_set_global_settings", { p_settings: settings });
    if (error) throw error;
    await loadAdminOverview();
    showToast("Platform settings saved.");
  } catch (error) {
    showToast(error.message || "Could not save platform settings.");
  } finally {
    if (button) button.disabled = false;
  }
});

const adminStaffForm = document.getElementById("adminStaffForm");
adminStaffForm?.addEventListener("submit", async event => {
  event.preventDefault();
  const button = adminStaffForm.querySelector('button[type="submit"]');
  const userId = document.getElementById("adminStaffUserId").value.trim();
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
    showToast("Enter a valid Auth user UUID.");
    return;
  }
  const permissions = [...adminStaffForm.querySelectorAll('input[name="admin_staff_scope"]:checked')].map(input => input.value);
  if (!permissions.length || permissions.length > 6) {
    showToast("Choose between one and six staff permission scopes.");
    return;
  }
  if (button) button.disabled = true;
  try {
    const { error } = await supabase.rpc("admin_set_staff_permissions", {
      p_user_id: userId,
      p_role: document.getElementById("adminStaffRole").value,
      p_permissions: permissions
    });
    if (error) throw error;
    adminStaffForm.reset();
    await loadAdminStaffPermissions();
    showToast("Staff access updated.");
  } catch (error) {
    showToast(error.message || "Could not update staff access.");
  } finally {
    if (button) button.disabled = false;
  }
});

async function loadAdminActivity() {
  const box = document.getElementById("adminActivityList");
  if (!box) return;
  box.replaceChildren();

  const search = document.createElement("input");
  search.type = "search";
  search.placeholder = "Search action, actor or ticket ID";
  search.setAttribute("aria-label","Search admin activity");
  const results = document.createElement("div");
  results.className = "admin-activity-results";
  const pagination = document.createElement("div");
  pagination.className = "admin-payment-pagination";
  const previousButton = document.createElement("button");
  previousButton.type = "button";
  previousButton.className = "btn secondary";
  previousButton.textContent = "Previous";
  const pageStatus = document.createElement("small");
  pageStatus.setAttribute("aria-live","polite");
  const nextButton = document.createElement("button");
  nextButton.type = "button";
  nextButton.className = "btn secondary";
  nextButton.textContent = "Next";
  pagination.append(previousButton,pageStatus,nextButton);
  box.append(search,results,pagination);

  let page = 0;
  let total = 0;
  let requestId = 0;
  let searchTimer = null;
  const pageSize = 25;

  async function loadPage() {
    const currentRequest = ++requestId;
    previousButton.disabled = true;
    nextButton.disabled = true;
    pageStatus.textContent = "Loading activity…";
    const { data, error } = await supabase.rpc("admin_list_activity_log_page", {
      p_search: search.value.trim(),
      p_limit: pageSize,
      p_offset: page * pageSize
    });
    if (currentRequest !== requestId) return;
    if (error) {
      results.textContent = "Admin activity is temporarily unavailable.";
      pageStatus.textContent = "Could not load activity.";
      console.warn("Admin activity error:",error);
      return;
    }
    const entries = Array.isArray(data?.entries) ? data.entries : [];
    total = Number(data?.total_count || 0);
    results.replaceChildren();
    if (!entries.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.textContent = total ? "No activity on this page." : "No activity matches this search.";
      results.append(empty);
    }
    entries.forEach(entry => {
      const item = document.createElement("p");
      item.className = "admin-activity-item";
      item.textContent = entry.action + " · Actor: " + entry.actor_id +
        (entry.ticket_id ? " · Ticket: " + entry.ticket_id : "") +
        " · " + new Date(entry.created_at).toLocaleString() +
        (entry.previous_status ? " · " + entry.previous_status + " → " + entry.new_status : "");
      results.append(item);
    });
    const first = total ? page * pageSize + 1 : 0;
    const last = Math.min((page + 1) * pageSize,total);
    pageStatus.textContent = total ? `Showing ${first}–${last} of ${total}` : "No activity";
    previousButton.disabled = page === 0;
    nextButton.disabled = (page + 1) * pageSize >= total;
  }

  previousButton.addEventListener("click", async () => {
    if (page <= 0) return;
    page--;
    await loadPage();
  });
  nextButton.addEventListener("click", async () => {
    if ((page + 1) * pageSize >= total) return;
    page++;
    await loadPage();
  });
  search.addEventListener("input", () => {
    if (searchTimer) clearTimeout(searchTimer);
    searchTimer = setTimeout(() => { page = 0; loadPage(); },300);
  });
  await loadPage();
}

document.querySelectorAll('[data-page="admin"]').forEach(button => {
  button.addEventListener("click", async () => {
    if (!authReady || !supabase) return;
    const { data: { user } } = await supabase.auth.getUser();
    if (user) await loadAdminDashboard(user);
  });
});

let socialContentReportTarget = null;

function openSocialContentReport(subjectType, subjectId) {
  const dialog = document.getElementById("socialContentReportDialog");
  if (!dialog || !authReady) {
    showToast("Please sign in before reporting content.");
    return;
  }
  socialContentReportTarget = { subjectType, subjectId };
  document.getElementById("socialContentReportForm")?.reset();
  if (!dialog.open) dialog.showModal();
}

document.getElementById("cancelSocialContentReport")?.addEventListener("click", () => {
  document.getElementById("socialContentReportDialog")?.close();
  socialContentReportTarget = null;
});

document.getElementById("socialContentReportForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!socialContentReportTarget || !supabase) return;
  const form = event.currentTarget;
  const submit = form.querySelector('button[type="submit"]');
  if (submit) submit.disabled = true;
  try {
    const { error } = await supabase.rpc("report_amora_social_content", {
      p_subject_type: socialContentReportTarget.subjectType,
      p_subject_id: socialContentReportTarget.subjectId,
      p_reason: document.getElementById("socialContentReportReason").value,
      p_details: document.getElementById("socialContentReportDetails").value.trim() || null
    });
    if (error) throw error;
    document.getElementById("socialContentReportDialog")?.close();
    form.reset();
    socialContentReportTarget = null;
    showToast("Thank you. Your report was sent to the moderation team.");
  } catch (error) {
    showToast(error.message || "Could not submit your report.");
  } finally {
    if (submit) submit.disabled = false;
  }
});

async function loadSocialHub(user) {
  const communitiesList = document.getElementById("communitiesList");
  const eventsList = document.getElementById("eventsList");
  if (!user || !supabase || !communitiesList || !eventsList) return;

  communitiesList.replaceChildren();
  eventsList.replaceChildren();

  try {
    const [communityResult, membershipResult] = await Promise.all([
      supabase.from("amora_communities")
        .select("id,name,topic,description,created_by,created_at")
        .eq("is_active", true)
        .order("created_at", { ascending: false })
        .limit(30),
      supabase.from("amora_community_members")
        .select("community_id")
        .eq("user_id", user.id)
    ]);
    if (communityResult.error) throw communityResult.error;
    if (membershipResult.error) throw membershipResult.error;

    const communities = communityResult.data || [];
    const communityIds = communities.map(item => item.id);
    const memberCountsResult = communityIds.length
      ? await supabase.rpc("get_amora_community_member_counts", { p_community_ids: communityIds })
      : { data: [], error: null };
    if (memberCountsResult.error) throw memberCountsResult.error;
    const joinedIds = new Set((membershipResult.data || []).map(row => row.community_id));
    const memberCounts = new Map((memberCountsResult.data || []).map(item => [item.community_id, Number(item.member_count)]));
    if (!communities.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.textContent = "No communities yet. Create the first one.";
      communitiesList.append(empty);
    }

    for (const community of communities) {
      const card = document.createElement("article");
      card.className = "social-hub-card";
      card.dataset.communityId = community.id;
      const heading = document.createElement("h3");
      heading.textContent = community.name;
      const topic = document.createElement("span");
      topic.className = "tag";
      topic.textContent = community.topic;
      const description = document.createElement("p");
      description.textContent = community.description;
      const memberCount = document.createElement("small");
      const totalMembers = memberCounts.get(community.id) || 0;
      memberCount.textContent = totalMembers + (totalMembers === 1 ? " member" : " members");
      card.append(heading, topic, description, memberCount);

      const joined = joinedIds.has(community.id);
      const membershipButton = document.createElement("button");
      membershipButton.type = "button";
      membershipButton.className = "btn secondary";
      membershipButton.textContent = joined ? "Leave community" : "Join community";
      membershipButton.addEventListener("click", async () => {
        membershipButton.disabled = true;
        try {
          const { error } = await supabase.rpc(joined ? "leave_amora_community" : "join_amora_community", {
            p_community_id: community.id
          });
          if (error) throw error;
          showToast(joined ? "You left " + community.name + "." : "You joined " + community.name + ".");
          await loadSocialHub(user);
        } catch (error) {
          showToast(error.message || "Could not update your membership.");
          membershipButton.disabled = false;
        }
      });
      card.append(membershipButton);
      if (community.created_by !== user.id) {
        const reportButton = document.createElement("button");
        reportButton.type = "button";
        reportButton.className = "btn secondary social-report-button";
        reportButton.textContent = "Report community";
        reportButton.addEventListener("click", () => openSocialContentReport("community", community.id));
        card.append(reportButton);
      }

      if (joined) {
        const postsHeading = document.createElement("h4");
        postsHeading.textContent = "Recent posts";
        card.append(postsHeading);

        const { data: posts, error: postsError } = await supabase
          .from("amora_community_posts")
          .select("id,user_id,body,created_at")
          .eq("community_id", community.id)
          .order("created_at", { ascending: false })
          .limit(5);
        if (postsError) {
          const unavailable = document.createElement("p");
          unavailable.className = "muted";
          unavailable.textContent = "Posts are temporarily unavailable.";
          card.append(unavailable);
        } else if (!posts?.length) {
          const emptyPosts = document.createElement("p");
          emptyPosts.className = "muted";
          emptyPosts.textContent = "No posts yet. Start the conversation.";
          card.append(emptyPosts);
        } else {
          posts.forEach(post => {
            const postCard = document.createElement("article");
            postCard.className = "social-hub-post-card";
            const postItem = document.createElement("p");
            postItem.className = "social-hub-post";
            postItem.textContent = post.body;
            postCard.append(postItem);
            if (post.user_id !== user.id) {
              const reportPostButton = document.createElement("button");
              reportPostButton.type = "button";
              reportPostButton.className = "btn secondary social-report-button";
              reportPostButton.textContent = "Report post";
              reportPostButton.addEventListener("click", () => openSocialContentReport("community_post", post.id));
              postCard.append(reportPostButton);
            } else {
              const deletePostButton = document.createElement("button");
              deletePostButton.type = "button";
              deletePostButton.className = "btn secondary social-report-button";
              deletePostButton.textContent = "Delete my post";
              deletePostButton.addEventListener("click", async () => {
                if (!window.confirm("Delete this community post?")) return;
                deletePostButton.disabled = true;
                try {
                  const { data: deleted, error: deleteError } = await supabase.rpc("delete_own_amora_community_post", {
                    p_post_id: post.id
                  });
                  if (deleteError) throw deleteError;
                  if (deleted !== true) throw new Error("This post is no longer available to delete.");
                  showToast("Your community post was deleted.");
                  await loadSocialHub(user);
                } catch (error) {
                  showToast(error.message || "Could not delete your post.");
                  deletePostButton.disabled = false;
                }
              });
              postCard.append(deletePostButton);
            }
            card.append(postCard);
          });
        }

        const postForm = document.createElement("form");
        postForm.className = "social-inline-form";
        const postInput = document.createElement("input");
        postInput.type = "text";
        postInput.maxLength = 1000;
        postInput.placeholder = "Share something with the community…";
        postInput.required = true;
        const postButton = document.createElement("button");
        postButton.type = "submit";
        postButton.className = "btn secondary";
        postButton.textContent = "Post";
        postForm.append(postInput, postButton);
        postForm.addEventListener("submit", async event => {
          event.preventDefault();
          const body = postInput.value.trim();
          if (!body) return;
          postButton.disabled = true;
          try {
            const { error } = await supabase.rpc("create_amora_community_post", {
              p_community_id: community.id,
              p_body: body
            });
            if (error) throw error;
            showToast("Community post shared.");
            await loadSocialHub(user);
          } catch (error) {
            showToast(error.message || "Could not publish your post.");
            postButton.disabled = false;
          }
        });
        card.append(postForm);
      }
      communitiesList.append(card);
    }
  } catch (error) {
    console.warn("Community hub unavailable:", error);
    const unavailable = document.createElement("p");
    unavailable.className = "muted";
    unavailable.textContent = error.message || "Communities are temporarily unavailable.";
    communitiesList.append(unavailable);
  }

  try {
    const { data: events, error } = await supabase.from("amora_events")
      .select("id,host_user_id,title,category,venue,starts_at,description,capacity,status")
      .eq("status", "planned")
      .gt("starts_at", new Date().toISOString())
      .order("starts_at", { ascending: true })
      .limit(30);
    if (error) throw error;

    const eventIds = (events || []).map(item => item.id);
    const [countsResult, rsvpsResult] = eventIds.length ? await Promise.all([
      supabase.rpc("get_amora_event_rsvp_counts", { p_event_ids: eventIds }),
      supabase.from("amora_event_rsvps").select("event_id,status").eq("user_id", user.id).in("event_id", eventIds)
    ]) : [{ data: [], error: null }, { data: [], error: null }];
    if (countsResult.error) throw countsResult.error;
    if (rsvpsResult.error) throw rsvpsResult.error;
    const counts = new Map((countsResult.data || []).map(item => [item.event_id, Number(item.going_count)]));
    const myRsvps = new Map((rsvpsResult.data || []).map(item => [item.event_id, item.status]));

    if (!events?.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.textContent = "No upcoming events yet. Be the first to host one.";
      eventsList.append(empty);
    }

    events?.forEach(eventItem => {
      const card = document.createElement("article");
      card.className = "social-hub-card";
      card.dataset.eventId = eventItem.id;
      const title = document.createElement("h3");
      title.textContent = eventItem.title;
      const category = document.createElement("span");
      category.className = "tag";
      category.textContent = eventItem.category;
      const details = document.createElement("p");
      details.textContent = eventItem.venue + " · " + new Date(eventItem.starts_at).toLocaleString();
      const description = document.createElement("p");
      description.textContent = eventItem.description;
      const going = counts.get(eventItem.id) || 0;
      const eventIsFull = eventItem.capacity != null && going >= Number(eventItem.capacity);
      const count = document.createElement("small");
      count.textContent = going + " going" +
        (eventItem.capacity ? " · " + eventItem.capacity + " places" + (eventIsFull ? " · Waitlist available" : "") : "");
      card.append(title, category, details, description, count);

      const myStatus = myRsvps.get(eventItem.id);
      const isHost = eventItem.host_user_id === user.id;
      const isFull = eventIsFull;
      const rsvpButton = document.createElement("button");
      rsvpButton.type = "button";
      rsvpButton.className = "btn secondary";
      rsvpButton.textContent = isHost ? "You're hosting"
        : myStatus === "going" ? "Leave event"
        : myStatus === "waitlisted" ? "Leave waitlist"
        : isFull ? "Join waitlist" : "I'm going";
      rsvpButton.disabled = isHost;
      if (!isHost) {
        rsvpButton.addEventListener("click", async () => {
          rsvpButton.disabled = true;
          try {
            const leaving = myStatus === "going" || myStatus === "waitlisted";
            const { error } = await supabase.rpc(leaving ? "leave_amora_event" : "rsvp_amora_event", {
              p_event_id: eventItem.id
            });
            if (error) throw error;
            showToast(myStatus === "waitlisted" ? "You left the event waitlist."
              : myStatus === "going" ? "You left the guest list."
              : isFull ? "You're on the event waitlist." : "You're on the guest list.");
            await loadSocialHub(user);
          } catch (error) {
            showToast(error.message || "Could not update your RSVP.");
            rsvpButton.disabled = false;
          }
        });
      }
      card.append(rsvpButton);
      if (!isHost) {
        const reportEventButton = document.createElement("button");
        reportEventButton.type = "button";
        reportEventButton.className = "btn secondary social-report-button";
        reportEventButton.textContent = "Report event";
        reportEventButton.addEventListener("click", () => openSocialContentReport("event", eventItem.id));
        card.append(reportEventButton);
      }
      if (isHost) {
        const cancelButton = document.createElement("button");
        cancelButton.type = "button";
        cancelButton.className = "btn danger";
        cancelButton.textContent = "Cancel event";
        cancelButton.addEventListener("click", async () => {
          if (!window.confirm("Cancel this event? Members will no longer see it in upcoming events.")) return;
          cancelButton.disabled = true;
          try {
            const { error } = await supabase.rpc("cancel_amora_event", { p_event_id: eventItem.id });
            if (error) throw error;
            showToast("Event cancelled.");
            await loadSocialHub(user);
          } catch (error) {
            showToast(error.message || "Could not cancel this event.");
            cancelButton.disabled = false;
          }
        });
        card.append(cancelButton);
      }
      eventsList.append(card);
    });
  } catch (error) {
    console.warn("Events hub unavailable:", error);
    const unavailable = document.createElement("p");
    unavailable.className = "muted";
    unavailable.textContent = error.message || "Events are temporarily unavailable.";
    eventsList.append(unavailable);
  }

  await Promise.all([loadGroupDates(user), loadMusicShares(user)]);
}

async function loadGroupDates(user) {
  const invitees = document.getElementById("groupDateInvitees");
  const list = document.getElementById("groupDatesList");
  if (!user || !supabase || !invitees || !list) return;
  invitees.replaceChildren();
  list.replaceChildren();

  try {
    const { data: matches, error: matchesError } = await supabase.from("matches")
      .select("user_a,user_b")
      .or("user_a.eq." + user.id + ",user_b.eq." + user.id);
    if (matchesError) throw matchesError;
    const matchedIds = [...new Set((matches || []).map(row => row.user_a === user.id ? row.user_b : row.user_a).filter(Boolean))];

    if (!matchedIds.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.textContent = "You need a match before you can invite someone to a group date.";
      invitees.append(empty);
    } else {
      const { data: profiles, error: profilesError } = await supabase.from("profiles")
        .select("id,display_name,username")
        .in("id", matchedIds);
      if (profilesError) throw profilesError;
      (profiles || []).forEach(profile => {
        const label = document.createElement("label");
        label.className = "check";
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.name = "group_date_invitee";
        checkbox.value = profile.id;
        const textNode = document.createElement("span");
        textNode.textContent = profile.display_name || profile.username || "Amora member";
        label.append(checkbox, textNode);
        invitees.append(label);
      });
    }
  } catch (error) {
    console.warn("Group date invitees unavailable:", error);
    const unavailable = document.createElement("p");
    unavailable.className = "muted";
    unavailable.textContent = "Your matched members could not be loaded.";
    invitees.append(unavailable);
  }

  try {
    const { data: memberships, error: membershipsError } = await supabase.from("amora_group_date_members")
      .select("group_date_id,status")
      .eq("user_id", user.id);
    if (membershipsError) throw membershipsError;
    const ids = (memberships || []).map(row => row.group_date_id);
    if (!ids.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.textContent = "No group date invitations yet.";
      list.append(empty);
      return;
    }
    const { data: dates, error: datesError } = await supabase.from("amora_group_dates")
      .select("id,host_user_id,title,venue,starts_at,description,status")
      .in("id", ids)
      .order("starts_at", { ascending: true });
    if (datesError) throw datesError;

    for (const date of dates || []) {
      const membership = memberships.find(row => row.group_date_id === date.id);
      const card = document.createElement("article");
      card.className = "social-hub-card";
      const title = document.createElement("h3");
      title.textContent = date.title;
      const details = document.createElement("p");
      details.textContent = date.venue + " · " + new Date(date.starts_at).toLocaleString();
      const description = document.createElement("p");
      description.textContent = date.description || "";
      const status = document.createElement("small");
      status.textContent = "Your response: " + (membership?.status || "invited") +
        (date.status === "cancelled" ? " · Group date cancelled" : "");
      card.append(title, details, description, status);

      if (date.host_user_id === user.id && date.status === "planned" && Date.parse(date.starts_at) > Date.now()) {
        const cancelDateButton = document.createElement("button");
        cancelDateButton.type = "button";
        cancelDateButton.className = "btn secondary";
        cancelDateButton.textContent = "Cancel group date";
        cancelDateButton.addEventListener("click", async () => {
          if (!window.confirm("Cancel this group date and notify invited members?")) return;
          cancelDateButton.disabled = true;
          try {
            const { error: cancelError } = await supabase.rpc("cancel_amora_group_date", {
              p_group_date_id: date.id
            });
            if (cancelError) throw cancelError;
            showToast("Group date cancelled.");
            await loadGroupDates(user);
          } catch (error) {
            showToast(error.message || "Could not cancel this group date.");
            cancelDateButton.disabled = false;
          }
        });
        card.append(cancelDateButton);
      }

      const { data: roster, error: rosterError } = await supabase.rpc("get_amora_group_date_roster", {
        p_group_date_id: date.id
      });
      if (!rosterError && roster?.length) {
        const names = document.createElement("p");
        names.className = "muted";
        names.textContent = "Attending: " + roster.filter(person => person.status === "accepted")
          .map(person => person.display_name || person.username || "Member").join(", ");
        card.append(names);
      }

      if (membership?.status === "invited" && date.host_user_id !== user.id) {
        const actions = document.createElement("div");
        actions.className = "social-inline-form";
        ["accepted", "declined"].forEach(response => {
          const button = document.createElement("button");
          button.type = "button";
          button.className = "btn secondary";
          button.textContent = response === "accepted" ? "Accept" : "Decline";
          button.addEventListener("click", async () => {
            button.disabled = true;
            try {
              const { error } = await supabase.rpc("respond_amora_group_date", {
                p_group_date_id: date.id,
                p_response: response
              });
              if (error) throw error;
              showToast(response === "accepted" ? "Group date accepted." : "Invitation declined.");
              await loadGroupDates(user);
            } catch (error) {
              showToast(error.message || "Could not update your response.");
              button.disabled = false;
            }
          });
          actions.append(button);
        });
        card.append(actions);
      }
      list.append(card);
    }
  } catch (error) {
    console.warn("Group dates unavailable:", error);
    const unavailable = document.createElement("p");
    unavailable.className = "muted";
    unavailable.textContent = error.message || "Group dates are temporarily unavailable.";
    list.append(unavailable);
  }
}

async function loadMusicShares(user) {
  const list = document.getElementById("musicSharesList");
  if (!user || !supabase || !list) return;
  list.replaceChildren();
  try {
    const { data: shares, error } = await supabase.from("amora_music_shares")
      .select("id,user_id,title,artist,music_url,note,created_at")
      .order("created_at", { ascending: false })
      .limit(30);
    if (error) throw error;
    if (!shares?.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.textContent = "No music shares from your matches yet.";
      list.append(empty);
      return;
    }
    shares.forEach(share => {
      const card = document.createElement("article");
      card.className = "social-hub-card";
      card.dataset.musicShareId = share.id;
      const title = document.createElement("h3");
      title.textContent = share.title;
      const artist = document.createElement("p");
      artist.textContent = "By " + share.artist;
      card.append(title, artist);
      if (share.note) {
        const note = document.createElement("p");
        note.textContent = share.note;
        card.append(note);
      }
      if (share.music_url) {
        const link = document.createElement("a");
        link.href = share.music_url;
        link.target = "_blank";
        link.rel = "noopener noreferrer";
        link.textContent = "Open music link";
        card.append(link);
      }
      if (share.user_id !== user.id) {
        const reportButton = document.createElement("button");
        reportButton.type = "button";
        reportButton.className = "btn secondary social-report-button";
        reportButton.textContent = "Report music share";
        reportButton.addEventListener("click", () => openSocialContentReport("music_share", share.id));
        card.append(reportButton);
      }
      if (share.user_id === user.id) {
        const remove = document.createElement("button");
        remove.type = "button";
        remove.className = "btn secondary";
        remove.textContent = "Delete share";
        remove.addEventListener("click", async () => {
          remove.disabled = true;
          try {
            const { error } = await supabase.rpc("delete_amora_music_share", { p_share_id: share.id });
            if (error) throw error;
            await loadMusicShares(user);
            showToast("Music share deleted.");
          } catch (error) {
            showToast(error.message || "Could not delete music share.");
            remove.disabled = false;
          }
        });
        card.append(remove);
      }
      list.append(card);
    });
  } catch (error) {
    console.warn("Music shares unavailable:", error);
    const unavailable = document.createElement("p");
    unavailable.className = "muted";
    unavailable.textContent = error.message || "Music discovery is temporarily unavailable.";
    list.append(unavailable);
  }
}

const groupDateCreateForm = document.getElementById("groupDateCreateForm");
groupDateCreateForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) { showToast("Please wait while Amora connects."); return; }
  const button = groupDateCreateForm.querySelector('button[type="submit"]');
  if (button) button.disabled = true;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in to plan a group date.");
    const inviteeIds = [...groupDateCreateForm.querySelectorAll('input[name="group_date_invitee"]:checked')].map(input => input.value);
    if (!inviteeIds.length) throw new Error("Choose at least one matched member to invite.");
    const startsAt = new Date(document.getElementById("groupDateStartsAt").value);
    if (Number.isNaN(startsAt.getTime()) || startsAt <= new Date()) throw new Error("Choose a future group date and time.");
    const { error } = await supabase.rpc("create_amora_group_date", {
      p_title: document.getElementById("groupDateTitle").value.trim(),
      p_venue: document.getElementById("groupDateVenue").value.trim(),
      p_starts_at: startsAt.toISOString(),
      p_description: document.getElementById("groupDateDescription").value.trim(),
      p_invitee_ids: inviteeIds
    });
    if (error) throw error;
    groupDateCreateForm.reset();
    showToast("Group date invitations sent.");
    await loadGroupDates(user);
  } catch (error) {
    showToast(error.message || "Could not create group date.");
  } finally {
    if (button) button.disabled = false;
  }
});

const musicShareCreateForm = document.getElementById("musicShareCreateForm");
musicShareCreateForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) { showToast("Please wait while Amora connects."); return; }
  const button = musicShareCreateForm.querySelector('button[type="submit"]');
  if (button) button.disabled = true;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in to share music.");
    const urlValue = document.getElementById("musicShareUrl").value.trim();
    if (urlValue && !/^https:\/\//i.test(urlValue)) throw new Error("Music links must use HTTPS.");
    const { error } = await supabase.rpc("create_amora_music_share", {
      p_title: document.getElementById("musicShareTitle").value.trim(),
      p_artist: document.getElementById("musicShareArtist").value.trim(),
      p_music_url: urlValue || null,
      p_note: document.getElementById("musicShareNote").value.trim() || null
    });
    if (error) throw error;
    musicShareCreateForm.reset();
    showToast("Music shared with your matches.");
    await loadMusicShares(user);
  } catch (error) {
    showToast(error.message || "Could not share music.");
  } finally {
    if (button) button.disabled = false;
  }
});

const communityCreateForm = document.getElementById("communityCreateForm");
communityCreateForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) { showToast("Please wait while Amora connects."); return; }
  const button = communityCreateForm.querySelector('button[type="submit"]');
  if (button) button.disabled = true;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in to create a community.");
    const { error } = await supabase.rpc("create_amora_community", {
      p_name: document.getElementById("communityName").value.trim(),
      p_topic: document.getElementById("communityTopic").value,
      p_description: document.getElementById("communityDescription").value.trim()
    });
    if (error) throw error;
    communityCreateForm.reset();
    showToast("Your community has been created.");
    await loadSocialHub(user);
  } catch (error) {
    showToast(error.message || "Could not create community.");
  } finally {
    if (button) button.disabled = false;
  }
});

const eventCreateForm = document.getElementById("eventCreateForm");
eventCreateForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) { showToast("Please wait while Amora connects."); return; }
  const button = eventCreateForm.querySelector('button[type="submit"]');
  if (button) button.disabled = true;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in to host an event.");
    const startsAtValue = document.getElementById("eventStartsAt").value;
    const startsAt = startsAtValue ? new Date(startsAtValue) : null;
    if (!startsAt || Number.isNaN(startsAt.getTime()) || startsAt <= new Date()) throw new Error("Choose a future event date and time.");
    const capacityValue = document.getElementById("eventCapacity").value.trim();
    const capacity = capacityValue ? Number(capacityValue) : null;
    if (capacity !== null && (!Number.isInteger(capacity) || capacity < 2 || capacity > 200)) throw new Error("Event capacity must be between 2 and 200.");
    const { error } = await supabase.rpc("create_amora_event", {
      p_title: document.getElementById("eventTitle").value.trim(),
      p_category: document.getElementById("eventCategory").value,
      p_venue: document.getElementById("eventVenue").value.trim(),
      p_starts_at: startsAt.toISOString(),
      p_description: document.getElementById("eventDescription").value.trim(),
      p_capacity: capacity
    });
    if (error) throw error;
    eventCreateForm.reset();
    showToast("Your event has been created.");
    await loadSocialHub(user);
  } catch (error) {
    showToast(error.message || "Could not create event.");
  } finally {
    if (button) button.disabled = false;
  }
});

document.querySelectorAll('[data-page="connect"]').forEach(button => {
  button.addEventListener("click", async () => {
    if (!authReady || !supabase) return;
    const { data: { session } } = await supabase.auth.getSession();
    if (session?.user) await loadSocialHub(session.user);
  });
});

// AMORA MEMBER PROFILE

function updateProfileCompletionGuidance() {
  const panel = document.getElementById("profileCompletionPanel");
  if (!panel) return;

  const value = id => String(document.getElementById(id)?.value || "").trim();
  const photo = document.getElementById("profilePhotoPreview");
  const avatarComplete = Boolean(photo && photo.style.display !== "none" && photo.getAttribute("src"));
  const interests = value("datingInterests").split(",").map(item => item.trim()).filter(Boolean);
  const personalityComplete = ["personalityWeekend","personalityCommunication","personalityFirstDate","personalityPace"]
    .some(id => Boolean(value(id)));
  const publicDetailsComplete = ["profileFavoriteMusic","profileEducation","profileOccupation","profileLanguages","profilePromptOneAnswer","profilePromptTwoAnswer"]
    .some(id => Boolean(value(id)));
  const galleryComplete = document.querySelectorAll("#profileGalleryGrid .profile-gallery-item").length > 0;

  const checks = [
    { label: "Display name", complete: Boolean(value("profileDisplayName")) },
    { label: "Username", complete: Boolean(value("profileUsername")) },
    { label: "Profile photo", complete: avatarComplete },
    { label: "About me", complete: Boolean(value("profileBio")) },
    { label: "Country", complete: Boolean(value("profileCountry")) },
    { label: "Gender", complete: Boolean(value("datingGender")) },
    { label: "Dating intention", complete: Boolean(value("datingIntention")) },
    { label: "At least one interest", complete: interests.length > 0 },
    { label: "Connection style", complete: personalityComplete },
    { label: "Gallery photo", complete: galleryComplete },
    { label: "Extra profile details", complete: publicDetailsComplete }
  ];

  const completed = checks.filter(item => item.complete).length;
  const percent = Math.round(completed / checks.length * 100);
  const progress = document.getElementById("profileCompletionProgress");
  const percentLabel = document.getElementById("profileCompletionPercent");
  const hint = document.getElementById("profileCompletionHint");
  const list = document.getElementById("profileCompletionChecklist");
  if (progress) progress.value = percent;
  if (percentLabel) percentLabel.textContent = percent + "%";
  if (hint) {
    const next = checks.find(item => !item.complete);
    hint.textContent = next
      ? `Next step: add your ${next.label.toLowerCase()}.`
      : "Great work—your profile has all the essentials. Keep your details and photos up to date.";
  }
  if (list) {
    list.replaceChildren();
    checks.forEach(item => {
      const li = document.createElement("li");
      li.classList.toggle("complete", item.complete);
      li.textContent = `${item.complete ? "✓" : "○"} ${item.label}`;
      list.append(li);
    });
  }
}

["profileForm","datingPreferencesForm","profileDetailsForm"].forEach(id => {
  const form = document.getElementById(id);
  form?.addEventListener("input", updateProfileCompletionGuidance);
  form?.addEventListener("change", updateProfileCompletionGuidance);
});

async function loadMyProfile(user) {
  const form = document.getElementById("profileForm");
  if (!form || !user || !supabase) return;

  try {
    const { data, error } = await supabase
      .from("profiles")
      .select("display_name, username, bio, country, visibility, is_discoverable, incognito_enabled, avatar_url")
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
    const incognitoToggle = document.getElementById("profileIncognito");
    if (incognitoToggle) incognitoToggle.checked = data.incognito_enabled === true;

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

    await loadProfileGallery(user);
    await loadMyPublicProfileDetails(user);
    await loadDatingPreferences(user);
    await loadNotificationPreferences(user);
    await loadMessagePreferences(user);
    updateProfileCompletionGuidance();

  } catch (error) {
    console.error("Profile loading error:", error);
    showToast("Could not load your profile.");
  }
}

async function loadProfileGallery(user) {
  const grid = document.getElementById("profileGalleryGrid");
  if (!grid || !user || !supabase) return;
  grid.replaceChildren();

  try {
    const { data, error } = await supabase
      .from("member_profile_gallery")
      .select("id,storage_path,caption,position,created_at")
      .eq("user_id", user.id)
      .order("position", { ascending: true })
      .order("created_at", { ascending: true });

    if (error) throw error;
    const photos = data || [];
    if (!photos.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.textContent = "Your gallery is empty. Add a few photos to show more of your personality.";
      grid.append(empty);
      updateProfileCompletionGuidance();
      return;
    }

    for (const photo of photos) {
      const { data: signedData, error: signedError } = await supabase.storage
        .from("profile-media")
        .createSignedUrl(photo.storage_path, 60 * 60);
      if (signedError || !signedData?.signedUrl) {
        console.warn("Could not create a profile gallery URL:", signedError);
        continue;
      }

      const item = document.createElement("article");
      item.className = "profile-gallery-item";

      const image = document.createElement("img");
      image.src = signedData.signedUrl;
      image.alt = photo.caption || "Profile gallery photo";
      image.loading = "lazy";
      item.append(image);

      if (photo.caption) {
        const caption = document.createElement("p");
        caption.textContent = photo.caption;
        item.append(caption);
      }

      const remove = document.createElement("button");
      remove.type = "button";
      remove.className = "btn secondary";
      remove.textContent = "Remove photo";
      remove.addEventListener("click", async () => {
        if (!window.confirm("Remove this photo from your profile gallery?")) return;
        remove.disabled = true;
        try {
          const { error: storageError } = await supabase.storage
            .from("profile-media")
            .remove([photo.storage_path]);
          if (storageError) throw storageError;

          const { error: rowError } = await supabase
            .from("member_profile_gallery")
            .delete()
            .eq("id", photo.id)
            .eq("user_id", user.id);
          if (rowError) throw rowError;

          await loadProfileGallery(user);
          showToast("Gallery photo removed.");
        } catch (error) {
          showToast(error.message || "Could not remove this gallery photo.");
          remove.disabled = false;
        }
      });
      item.append(remove);
      grid.append(item);
    }
    updateProfileCompletionGuidance();

  } catch (error) {
    console.error("Profile gallery loading error:", error);
    const unavailable = document.createElement("p");
    unavailable.className = "muted";
    unavailable.textContent = "Your photo gallery is temporarily unavailable.";
    grid.append(unavailable);
    updateProfileCompletionGuidance();
  }
}

async function loadMyPublicProfileDetails(user) {
  const form = document.getElementById("profileDetailsForm");
  if (!form || !user || !supabase) return;

  try {
    const { data, error } = await supabase
      .from("member_profile_public_details")
      .select("favorite_music,education,occupation,languages,prompt_one,prompt_one_answer,prompt_two,prompt_two_answer")
      .eq("user_id", user.id)
      .maybeSingle();
    if (error) throw error;

    document.getElementById("profileFavoriteMusic").value = data?.favorite_music || "";
    document.getElementById("profileEducation").value = data?.education || "";
    document.getElementById("profileOccupation").value = data?.occupation || "";
    document.getElementById("profileLanguages").value = Array.isArray(data?.languages) ? data.languages.join(", ") : "";
    document.getElementById("profilePromptOne").value = data?.prompt_one || "";
    document.getElementById("profilePromptOneAnswer").value = data?.prompt_one_answer || "";
    document.getElementById("profilePromptTwo").value = data?.prompt_two || "";
    document.getElementById("profilePromptTwoAnswer").value = data?.prompt_two_answer || "";
  } catch (error) {
    console.warn("Could not load public profile details:", error);
  }
}

async function loadDatingPreferences(user) {
  const form = document.getElementById("datingPreferencesForm");
  if (!form || !user || !supabase) return;
  try {
    const { data, error } = await supabase.from("member_match_profiles")
      .select("gender,relationship_intention,preferred_intentions,interests,lifestyle_tags,personality_answers,preferred_genders,preferred_min_age,preferred_max_age,preferred_max_distance_km")
      .eq("user_id", user.id).maybeSingle();
    if (error) throw error;
    document.getElementById("datingGender").value = data?.gender || "";
    document.getElementById("datingIntention").value = data?.relationship_intention || "";
    document.getElementById("datingMinAge").value = data?.preferred_min_age ?? 18;
    document.getElementById("datingMaxAge").value = data?.preferred_max_age ?? 99;
    document.getElementById("datingMaxDistance").value = data?.preferred_max_distance_km ?? "";
    document.getElementById("datingInterests").value = Array.isArray(data?.interests) ? data.interests.join(", ") : "";
    document.getElementById("datingLifestyleTags").value = Array.isArray(data?.lifestyle_tags) ? data.lifestyle_tags.join(", ") : "";
    const preferredGenders = data?.preferred_genders || ["male","female","nonbinary"];
    form.querySelectorAll('input[name="preferred_gender"]').forEach(input => input.checked = preferredGenders.includes(input.value));
    const preferredIntentions = data?.preferred_intentions || ["serious","casual"];
    form.querySelectorAll('input[name="preferred_intention"]').forEach(input => input.checked = preferredIntentions.includes(input.value));
    const answers = data?.personality_answers || {};
    document.getElementById("personalityWeekend").value = answers.weekend || "";
    document.getElementById("personalityCommunication").value = answers.communication || "";
    document.getElementById("personalityFirstDate").value = answers.first_date || "";
    document.getElementById("personalityPace").value = answers.pace || "";
  } catch (error) {
    console.warn("Could not load dating preferences:", error);
  }
}

// AMORA MEMBER DASHBOARD
async function loadMemberDashboard(user) {
  if (!user || !supabase) return;

  try {
    const { data, error } = await supabase
      .from("profiles")
      .select("display_name, username, bio, avatar_url")
      .eq("id", user.id)
      .maybeSingle();

    if (error) throw error;

    const welcome = document.getElementById("dashboardWelcome");
    const profileStatus = document.getElementById("dashboardProfileStatus");

    if (!data) return;
    const { data: subscriptions, error: subscriptionError } = await supabase
  .from("membership_subscriptions")
  .select("plan, current_period_start, current_period_end")
  .eq("user_id", user.id)
  .eq("status", "active")
  .order("current_period_end", { ascending: false, nullsFirst: false });

if (subscriptionError) throw subscriptionError;

const now = Date.now();
const activeSubscription = (subscriptions || []).find(subscription => {
  const startsAt = subscription.current_period_start
    ? Date.parse(subscription.current_period_start) : 0;
  const endsAt = subscription.current_period_end
    ? Date.parse(subscription.current_period_end) : Infinity;
  return startsAt <= now && endsAt > now;
});
const currentPlan = activeSubscription?.plan || "free";

const planNames = {
  free: "Free Member",
  plus: "Plus Member",
  vip: "VIP Member",
  premium: "Premium Member"
};

const planElement = document.getElementById("dashboardPlan");
const badgeElement = document.getElementById("dashboardBadge");

if (planElement) {
  planElement.textContent = planNames[currentPlan] || "Free Member";
}

if (badgeElement) {
  badgeElement.textContent = currentPlan.toUpperCase();
}
const profileBadge = document.getElementById("profileMembershipBadge");

if (profileBadge) {
  profileBadge.textContent = currentPlan.toUpperCase() + " MEMBER";
  profileBadge.className = "membership-badge " + currentPlan + "-badge";
}
    if (welcome) {
      welcome.textContent =
        `Welcome back, ${data.display_name || data.username || "Member"}!`;
    }

    if (profileStatus) {
      const complete =
        data.display_name && data.username && data.bio && data.avatar_url;

      profileStatus.textContent = complete
        ? "Your profile is looking good!"
        : "Your profile needs a little more information.";
    }

    const matchesElement = document.getElementById("dashboardMatches");
    if (matchesElement) {
      const { count, error: matchesError } = await supabase
        .from("matches")
        .select("id", { count: "exact", head: true })
        .or(`user_a.eq.${user.id},user_b.eq.${user.id}`);

      if (matchesError) throw matchesError;

      const totalMatches = count || 0;
      matchesElement.textContent =
        `${totalMatches} ${totalMatches === 1 ? "match" : "matches"}`;
    }

    const notificationElement = document.getElementById("dashboardNotifications");
    if (notificationElement) {
      const { count, error: notificationError } = await supabase
        .from("notifications")
        .select("id", { count: "exact", head: true })
        .eq("user_id", user.id)
        .is("read_at", null);

      if (notificationError) throw notificationError;

      notificationElement.textContent = count
        ? `${count} unread notification${count === 1 ? "" : "s"}`
        : "You're all caught up.";
    }

  } catch (error) {
    console.error("Dashboard loading error:", error);
  }
}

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
    .channel(`typing:${conversationId}`)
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

// LIVE PRIVATE MESSAGE UPDATES
async function setupMessageUpdates(conversationId) {
  if (messageChannel) {
    await supabase.removeChannel(messageChannel);
    messageChannel = null;
  }

  messageChannel = supabase
    .channel(`messages:${conversationId}`)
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

        await loadConversationMessages(
          conversationId,
          { id: activeChatUserId }
        );
      }
    )
    .subscribe();
}

let messageHistoryCursor = null;
let messageHistoryHasMore = false;
let messageHistoryRequestId = 0;
let messageHistoryOlderLoading = false;

async function loadConversationMessages(conversationId, user, options = {}) {
  const messagesBox = document.getElementById("chatMessages");
  const olderButton = document.getElementById("loadOlderMessagesButton");
  const loadOlder = options.older === true;
  if (!messagesBox || !user || !supabase) return;
  if (loadOlder && (!messageHistoryCursor || messageHistoryOlderLoading)) return;

  const requestId = loadOlder ? messageHistoryRequestId : ++messageHistoryRequestId;
  if (loadOlder) messageHistoryOlderLoading = true;
  const previousHeight = messagesBox.scrollHeight;
  if (!loadOlder) {
    messageHistoryCursor = null;
    messageHistoryHasMore = false;
    messagesBox.replaceChildren();
  }
  if (olderButton) {
    olderButton.disabled = true;
    olderButton.textContent = "Loading…";
  }

  try {
    let messageQuery = supabase.from("messages")
      .select("id,sender_id,body,created_at,message_type,media_path,media_mime_type,duration_seconds,read_at")
      .eq("conversation_id", conversationId)
      .order("created_at", { ascending: false })
      .order("id", { ascending: false })
      .limit(50);
    if (loadOlder && messageHistoryCursor) {
      messageQuery = messageQuery.or(
        `created_at.lt.${messageHistoryCursor.created_at},and(created_at.eq.${messageHistoryCursor.created_at},id.lt.${messageHistoryCursor.id})`
      );
    }

    const { data: newestFirst, error } = await messageQuery;
    if (error) throw error;
    if (requestId !== messageHistoryRequestId || activeConversationId !== conversationId) return;
    const messages = (newestFirst || []).reverse();

    messageHistoryHasMore = (newestFirst || []).length === 50;
    if (messages.length) messageHistoryCursor = { created_at: messages[0].created_at, id: messages[0].id };

    if (!messages.length && !loadOlder) {
      messagesBox.textContent = "No messages yet. Say hello!";
      return;
    }

    const messageIds = messages.map(message => message.id);
    const { data: reactions, error: reactionsError } = messageIds.length
      ? await supabase.from("message_reactions")
          .select("message_id,user_id,emoji")
          .in("message_id", messageIds)
      : { data: [], error: null };
    if (reactionsError) console.warn("Could not load message reactions:", reactionsError);
    if (requestId !== messageHistoryRequestId || activeConversationId !== conversationId) return;

    const reactionsByMessage = new Map();
    (reactions || []).forEach(reaction => {
      if (!reactionsByMessage.has(reaction.message_id)) reactionsByMessage.set(reaction.message_id, []);
      reactionsByMessage.get(reaction.message_id).push(reaction);
    });

    const fragment = document.createDocumentFragment();
    for (const message of messages) {
      const isSent = message.sender_id === user.id;
      const item = document.createElement("article");
      item.className = isSent ? "chat-message sent" : "chat-message received";

      if (message.body) {
        const body = document.createElement("p");
        body.textContent = message.body;
        item.append(body);
      }

      if (message.media_path && ["image", "video", "voice"].includes(message.message_type)) {
        const { data: signed, error: signedError } = await supabase.storage
          .from("chat-media")
          .createSignedUrl(message.media_path, 60 * 60);
        if (signedError || !signed?.signedUrl) {
          const unavailable = document.createElement("p");
          unavailable.className = "chat-media-unavailable";
          unavailable.textContent = "Attachment unavailable.";
          item.append(unavailable);
        } else if (message.message_type === "image") {
          const image = document.createElement("img");
          image.className = "chat-message-image";
          image.src = signed.signedUrl;
          image.alt = "Image attachment";
          image.loading = "lazy";
          item.append(image);
        } else if (message.message_type === "video") {
          const video = document.createElement("video");
          video.className = "chat-message-video";
          video.src = signed.signedUrl;
          video.controls = true;
          video.playsInline = true;
          item.append(video);
        } else {
          const audio = document.createElement("audio");
          audio.className = "chat-message-audio";
          audio.src = signed.signedUrl;
          audio.controls = true;
          item.append(audio);
        }
      }

      const meta = document.createElement("small");
      meta.textContent = new Date(message.created_at).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
      if (isSent) meta.textContent += message.read_at ? " · Seen" : " · Sent";
      item.append(meta);

      const messageReactions = reactionsByMessage.get(message.id) || [];
      const reactionBar = document.createElement("div");
      reactionBar.className = "chat-message-reactions";
      ["❤️", "😂", "👍", "😍"].forEach(emoji => {
        const matching = messageReactions.filter(reaction => reaction.emoji === emoji);
        const mine = matching.some(reaction => reaction.user_id === user.id);
        const reactionButton = document.createElement("button");
        reactionButton.type = "button";
        reactionButton.className = mine ? "chat-reaction is-active" : "chat-reaction";
        reactionButton.textContent = matching.length ? emoji + " " + matching.length : emoji;
        reactionButton.setAttribute("aria-label", emoji + " reaction: " + matching.length);
        reactionButton.addEventListener("click", async () => {
          reactionButton.disabled = true;
          try {
            const result = mine
              ? await supabase.from("message_reactions").delete()
                  .eq("message_id", message.id).eq("user_id", user.id).eq("emoji", emoji)
              : await supabase.from("message_reactions").insert({ message_id: message.id, user_id: user.id, emoji });
            if (result.error) throw result.error;
            await loadConversationMessages(conversationId, user);
          } catch (error) {
            showToast(error.message || "Could not update reaction.");
            reactionButton.disabled = false;
          }
        });
        reactionBar.append(reactionButton);
      });
      item.append(reactionBar);
      fragment.append(item);
    }

    if (loadOlder) {
      messagesBox.prepend(fragment);
      messagesBox.scrollTop = messagesBox.scrollHeight - previousHeight;
    } else {
      messagesBox.append(fragment);
      messagesBox.scrollTop = messagesBox.scrollHeight;
    }

    const { error: readError } = await supabase.rpc("mark_amora_conversation_read", {
      p_conversation_id: conversationId
    });
    if (readError) console.warn("Could not update message read receipts:", readError);
  } catch (error) {
    if (requestId === messageHistoryRequestId) {
      console.error("Conversation messages error:", error);
      showToast(error.message || "Could not load messages.");
    }
  } finally {
    if (loadOlder) messageHistoryOlderLoading = false;
    if (requestId === messageHistoryRequestId && olderButton) {
      olderButton.hidden = !messageHistoryHasMore;
      olderButton.disabled = false;
      olderButton.textContent = "Load older messages";
    }
  }
}

document.getElementById("loadOlderMessagesButton")?.addEventListener("click", async () => {
  if (!activeConversationId) return;
  const { data: { user }, error } = await supabase.auth.getUser();
  if (error || !user) {
    showToast("Please log in again.");
    return;
  }
  await loadConversationMessages(activeConversationId, user, { older: true });
});

async function openConversation(conversationId, memberName, user, avatarUrl = "") {
  activeConversationId = conversationId;
  await setupTypingIndicator(conversationId, user);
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
      .eq("moderation_status", "approved")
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
  const messagesSummary =
    document.getElementById("dashboardMessages");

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

      if (messagesSummary) {
        messagesSummary.textContent = "No conversations yet";
      }

      return;
    }

    if (messagesSummary) {
      messagesSummary.textContent =
        `${visibleMatches.length} ${
          visibleMatches.length === 1 ? "conversation" : "conversations"
        }`;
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

    const conversationIds = [...conversationMap.values()];
    const unreadCounts = new Map();
    if (conversationIds.length) {
      const { data: unreadMessages, error: unreadError } = await supabase
        .from("messages")
        .select("conversation_id")
        .in("conversation_id", conversationIds)
        .neq("sender_id", user.id)
        .is("read_at", null);
      if (unreadError) throw unreadError;
      (unreadMessages || []).forEach(message => {
        unreadCounts.set(message.conversation_id, (unreadCounts.get(message.conversation_id) || 0) + 1);
      });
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

      const unreadCount = unreadCounts.get(conversationId) || 0;
      let unreadBadge = null;
      if (unreadCount > 0) {
        unreadBadge = document.createElement("span");
        unreadBadge.className = "conversation-unread-count";
        unreadBadge.textContent = unreadCount > 99 ? "99+" : String(unreadCount);
        unreadBadge.setAttribute("aria-label", unreadCount + " unread messages");
      }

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
      button.append(avatar, details, meta);
      if (unreadBadge) button.append(unreadBadge);
      button.append(presence);
      button.addEventListener("click", async () => {
        document.querySelectorAll("#conversationsList .conversation-button").forEach(item => item.classList.remove("active"));
        button.classList.add("active");
        await openConversation(conversationId, memberName, user, profile?.avatar_url || "");
        unreadBadge?.remove();
      });

      list.append(button);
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
    button.hidden = !searchable.includes(query);
  });
}
conversationSearch?.addEventListener("input", () => filterAmoraConversations(conversationSearch.value));
messageSearchHeader?.addEventListener("input", () => {
  const query = messageSearchHeader.value.trim().toLowerCase();
  document.querySelectorAll("#chatMessages .chat-message").forEach(message => {
    message.hidden = !message.textContent.toLowerCase().includes(query);
  });
});

document.getElementById("backToConversations")?.addEventListener("click", () => {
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
let activeVoiceRecorder = null;
let activeVoiceStream = null;
let activeVoiceChunks = [];
let voiceRecordingTimeout = null;

const recordVoiceNoteButton = document.getElementById("recordVoiceNoteButton");
const voiceRecordingStatus = document.getElementById("voiceRecordingStatus");
const messageAttachmentInput = document.getElementById("messageAttachment");

recordVoiceNoteButton?.addEventListener("click", async () => {
  if (activeVoiceRecorder?.state === "recording") {
    activeVoiceRecorder.stop();
    return;
  }
  if (!navigator.mediaDevices?.getUserMedia || !window.MediaRecorder) {
    showToast("Voice recording isn't supported by this browser.");
    return;
  }

  try {
    activeVoiceStream = await navigator.mediaDevices.getUserMedia({ audio: true });
    const preferredType = MediaRecorder.isTypeSupported("audio/webm") ? "audio/webm" :
      MediaRecorder.isTypeSupported("audio/mp4") ? "audio/mp4" : "";
    activeVoiceRecorder = new MediaRecorder(activeVoiceStream, preferredType ? { mimeType: preferredType } : {});
    activeVoiceChunks = [];
    activeVoiceRecorder.addEventListener("dataavailable", event => {
      if (event.data?.size) activeVoiceChunks.push(event.data);
    });
    activeVoiceRecorder.addEventListener("stop", () => {
      const recordedType = activeVoiceRecorder?.mimeType || "audio/webm";
      const safeType = recordedType.startsWith("audio/mp4") ? "audio/mp4" : "audio/webm";
      const extension = safeType === "audio/mp4" ? "m4a" : "webm";
      const blob = new Blob(activeVoiceChunks, { type: safeType });
      const voiceFile = new File([blob], "voice-note-" + Date.now() + "." + extension, { type: safeType });
      const transfer = new DataTransfer();
      transfer.items.add(voiceFile);
      if (messageAttachmentInput) messageAttachmentInput.files = transfer.files;
      renderMessageAttachmentPreview(voiceFile);
      if (voiceRecordingStatus) {
        voiceRecordingStatus.hidden = false;
        voiceRecordingStatus.textContent = "Voice note ready to send.";
      }
      if (recordVoiceNoteButton) recordVoiceNoteButton.textContent = "🎙";
      activeVoiceStream?.getTracks().forEach(track => track.stop());
      activeVoiceStream = null;
      activeVoiceRecorder = null;
      activeVoiceChunks = [];
      if (voiceRecordingTimeout) clearTimeout(voiceRecordingTimeout);
      voiceRecordingTimeout = null;
    });
    activeVoiceRecorder.start();
    recordVoiceNoteButton.textContent = "■";
    if (voiceRecordingStatus) {
      voiceRecordingStatus.hidden = false;
      voiceRecordingStatus.textContent = "Recording… tap stop when finished (max 2 minutes).";
    }
    voiceRecordingTimeout = setTimeout(() => {
      if (activeVoiceRecorder?.state === "recording") activeVoiceRecorder.stop();
    }, 120000);
  } catch (error) {
    activeVoiceStream?.getTracks().forEach(track => track.stop());
    activeVoiceStream = null;
    activeVoiceRecorder = null;
    showToast(error.message || "Could not start voice recording.");
  }
});

const messageAttachmentName = document.getElementById("messageAttachmentName");
const messageAttachmentPreview = document.getElementById("messageAttachmentPreview");
let messageAttachmentPreviewUrl = null;

function renderMessageAttachmentPreview(file) {
  if (!messageAttachmentPreview) return;
  if (messageAttachmentPreviewUrl) {
    URL.revokeObjectURL(messageAttachmentPreviewUrl);
    messageAttachmentPreviewUrl = null;
  }
  messageAttachmentPreview.replaceChildren();
  if (messageAttachmentName) {
    messageAttachmentName.hidden = !file;
    messageAttachmentName.textContent = file ? file.name : "";
  }
  if (!file) {
    messageAttachmentPreview.hidden = true;
    return;
  }

  messageAttachmentPreviewUrl = URL.createObjectURL(file);
  let preview;
  if (file.type.startsWith("image/")) {
    preview = document.createElement("img");
    preview.alt = "Attachment preview";
  } else if (file.type.startsWith("video/")) {
    preview = document.createElement("video");
    preview.controls = true;
    preview.preload = "metadata";
  } else if (file.type.startsWith("audio/")) {
    preview = document.createElement("audio");
    preview.controls = true;
    preview.preload = "metadata";
  } else {
    messageAttachmentPreview.hidden = true;
    return;
  }
  preview.src = messageAttachmentPreviewUrl;
  messageAttachmentPreview.append(preview);
  messageAttachmentPreview.hidden = false;
}

messageAttachmentInput?.addEventListener("change", () => {
  renderMessageAttachmentPreview(messageAttachmentInput.files?.[0] || null);
});

const sendMessageForm = document.getElementById("sendMessageForm");
sendMessageForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !activeConversationId) {
    showToast("Open a conversation before sending a message.");
    return;
  }

  const messageInput = document.getElementById("messageInput");
  const message = messageInput?.value.trim() || "";
  const file = messageAttachmentInput?.files?.[0] || null;
  if (!message && !file) return;

  const allowedTypes = [
    "image/jpeg","image/png","image/webp","image/gif",
    "video/mp4","video/webm","video/quicktime",
    "audio/webm","audio/mp4","audio/m4a","audio/ogg"
  ];
  if (file && !allowedTypes.includes(file.type)) {
    showToast("Choose a supported image, video or audio file.");
    return;
  }
  if (file && file.size > 20 * 1024 * 1024) {
    showToast("Chat attachments must be 20 MB or smaller.");
    return;
  }

  const sendButton = sendMessageForm.querySelector('button[type="submit"]');
  if (sendButton) {
    sendButton.disabled = true;
    sendButton.textContent = "Sending…";
  }

  let uploadedMediaPath = null;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in again.");

    let messageType = "text";
    let mediaMimeType = null;
    if (file) {
      messageType = file.type.startsWith("image/") ? "image" : file.type.startsWith("video/") ? "video" : "voice";
      mediaMimeType = file.type;
      const extensions = {
        "image/jpeg":"jpg","image/png":"png","image/webp":"webp","image/gif":"gif",
        "video/mp4":"mp4","video/webm":"webm","video/quicktime":"mov",
        "audio/webm":"webm","audio/mp4":"m4a","audio/m4a":"m4a","audio/ogg":"ogg"
      };
      const extension = extensions[file.type] || "bin";
      uploadedMediaPath = activeConversationId + "/" + user.id + "/" + crypto.randomUUID() + "." + extension;
      const { error: uploadError } = await supabase.storage
        .from("chat-media")
        .upload(uploadedMediaPath, file, { upsert: false, contentType: file.type });
      if (uploadError) throw uploadError;
    }

    const { error } = await supabase.from("messages").insert({
      conversation_id: activeConversationId,
      sender_id: user.id,
      body: message,
      message_type: messageType,
      media_path: uploadedMediaPath,
      media_mime_type: mediaMimeType
    });
    if (error) throw error;
    uploadedMediaPath = null; // The object is now referenced by a committed message row.

    messageInput.value = "";
    if (messageAttachmentInput) messageAttachmentInput.value = "";
    renderMessageAttachmentPreview(null);
    if (typingSendTimeout) {
      clearTimeout(typingSendTimeout);
      typingSendTimeout = null;
    }
    await sendTypingStatus(false);
    stopTypingIndicator();
    if (messageCharacterCount) messageCharacterCount.textContent = "0 / 5000";
    await loadConversationMessages(activeConversationId, user);
  } catch (error) {
    if (uploadedMediaPath) {
      const { error: cleanupError } = await supabase.storage.from("chat-media").remove([uploadedMediaPath]);
      if (cleanupError) console.warn("Could not clean up an unlinked chat upload:", cleanupError);
    }
    console.error("Send message error:", error);
    showToast(error.message || "Could not send your message.");
  } finally {
    if (sendButton) {
      sendButton.disabled = false;
      sendButton.textContent = "➤";
    }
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
// AMORA NOTIFICATIONS
async function loadMessagePreferences(user) {
  const form = document.getElementById("messagePreferencesForm");
  if (!form || !user || !supabase) return;
  try {
    const { data, error } = await supabase.from("member_message_preferences")
      .select("share_read_receipts")
      .eq("user_id", user.id)
      .maybeSingle();
    if (error) throw error;
    document.getElementById("shareReadReceipts").checked = data?.share_read_receipts !== false;
  } catch (error) {
    console.warn("Could not load messaging preferences:", error);
  }
}

async function loadNotificationPreferences(user) {
  const form = document.getElementById("notificationPreferencesForm");
  if (!form || !user || !supabase) return;
  try {
    const { data, error } = await supabase
      .from("member_notification_preferences")
      .select("likes_matches,messages,moments,community_activity,music_discovery,quiet_hours_enabled,quiet_hours_start,quiet_hours_end,quiet_hours_timezone")
      .eq("user_id", user.id)
      .maybeSingle();
    if (error) throw error;
    if (!data) {
      const timezone = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
      document.getElementById("notifyTimezone").value = timezone;
      return;
    }
    document.getElementById("notifyLikesMatches").checked = data.likes_matches !== false;
    document.getElementById("notifyMessages").checked = data.messages !== false;
    document.getElementById("notifyMoments").checked = data.moments !== false;
    document.getElementById("notifyCommunity").checked = data.community_activity !== false;
    document.getElementById("notifyMusic").checked = data.music_discovery !== false;
    document.getElementById("notifyQuietHours").checked = data.quiet_hours_enabled === true;
    document.getElementById("notifyQuietStart").value = String(data.quiet_hours_start || "22:00").slice(0,5);
    document.getElementById("notifyQuietEnd").value = String(data.quiet_hours_end || "08:00").slice(0,5);
    document.getElementById("notifyTimezone").value = data.quiet_hours_timezone || "UTC";
  } catch (error) {
    console.warn("Could not load notification preferences:", error);
  }
}

function urlBase64ToUint8Array(base64String) {
  const padding = "=".repeat((4 - base64String.length % 4) % 4);
  const base64 = (base64String + padding).replace(/-/g, "+").replace(/_/g, "/");
  const raw = window.atob(base64);
  const output = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) output[i] = raw.charCodeAt(i);
  return output;
}

async function refreshPushControls(user) {
  const status = document.getElementById("pushNotificationStatus");
  const enableButton = document.getElementById("enablePushNotifications");
  const disableButton = document.getElementById("disablePushNotifications");
  if (!status || !enableButton || !disableButton) return;

  if (!user) {
    status.textContent = "Sign in to manage push alerts on this device.";
    enableButton.disabled = true;
    disableButton.hidden = true;
    return;
  }
  if (!("serviceWorker" in navigator) || !("PushManager" in window) || !("Notification" in window)) {
    status.textContent = "This browser does not support web push notifications.";
    enableButton.disabled = true;
    disableButton.hidden = true;
    return;
  }

  try {
    const registration = await navigator.serviceWorker.getRegistration();
    const subscription = registration ? await registration.pushManager.getSubscription() : null;
    const enabled = !!subscription;
    enableButton.hidden = enabled;
    disableButton.hidden = !enabled;
    enableButton.disabled = Notification.permission === "denied";
    status.textContent = enabled
      ? "Push alerts are enabled on this device."
      : Notification.permission === "denied"
        ? "Notifications are blocked in your browser settings."
        : "Push alerts are off on this device.";
  } catch (error) {
    status.textContent = "Could not check this device's push settings.";
    console.warn("Push status check failed:", error);
  }
}

async function syncPushSubscription(user) {
  if (!user || !supabase || !("serviceWorker" in navigator) ||
      !("PushManager" in window) || !("Notification" in window) ||
      Notification.permission !== "granted") return;
  try {
    const registration = await navigator.serviceWorker.ready;
    const subscription = await registration.pushManager.getSubscription();
    if (!subscription) return;
    const { error } = await supabase.functions.invoke("manage-push-subscription", {
      body: { action: "save", subscription: subscription.toJSON() }
    });
    if (error) throw error;
  } catch (error) {
    console.warn("Could not refresh this device's push subscription:", error);
  }
}

document.getElementById("enablePushNotifications")?.addEventListener("click", async () => {
  const button = document.getElementById("enablePushNotifications");
  if (!button || !supabase) return;
  button.disabled = true;
  let currentUser = null;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please sign in to enable push alerts.");
    currentUser = user;
    if (!("serviceWorker" in navigator) || !("PushManager" in window) || !("Notification" in window)) {
      throw new Error("This browser does not support web push notifications.");
    }

    const permission = Notification.permission === "granted"
      ? "granted"
      : await Notification.requestPermission();
    if (permission !== "granted") throw new Error("Notification permission was not granted.");

    const { data: keyData, error: keyError } = await supabase.functions.invoke("get-push-public-key", {
      body: {}
    });
    if (keyError) throw keyError;
    if (!keyData?.publicKey) throw new Error("Push notifications are not configured yet.");

    const registration = await navigator.serviceWorker.getRegistration();
    if (!registration) throw new Error("Amora's service worker is not ready. Refresh the app and try again.");
    let subscription = await registration.pushManager.getSubscription();
    if (!subscription) {
      subscription = await registration.pushManager.subscribe({
        userVisibleOnly: true,
        applicationServerKey: urlBase64ToUint8Array(keyData.publicKey)
      });
    }

    const { error: saveError } = await supabase.functions.invoke("manage-push-subscription", {
      body: { action: "save", subscription: subscription.toJSON() }
    });
    if (saveError) {
      await subscription.unsubscribe();
      throw saveError;
    }

    showToast("Push alerts are enabled on this device.");
    await refreshPushControls(user);
  } catch (error) {
    showToast(error.message || "Could not enable push alerts.");
    await refreshPushControls(currentUser);
  } finally {
    await refreshPushControls(currentUser);
  }
});

document.getElementById("disablePushNotifications")?.addEventListener("click", async () => {
  const button = document.getElementById("disablePushNotifications");
  if (!button || !supabase) return;
  button.disabled = true;
  let currentUser = null;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please sign in to manage push alerts.");
    currentUser = user;
    const registration = await navigator.serviceWorker.getRegistration();
    if (!registration) throw new Error("Amora's service worker is not ready. Refresh the app and try again.");
    const subscription = await registration.pushManager.getSubscription();
    if (subscription) {
      const { error: removeError } = await supabase.functions.invoke("manage-push-subscription", {
        body: { action: "remove", endpoint: subscription.endpoint }
      });
      await subscription.unsubscribe();
      if (removeError) throw removeError;
    }
    showToast("Push alerts are turned off on this device.");
    await refreshPushControls(user);
  } catch (error) {
    showToast(error.message || "Could not turn off push alerts.");
    await refreshPushControls(currentUser);
  } finally {
    button.disabled = false;
  }
});

async function openNotificationTarget(notification, user) {
  if (!notification || !user) return;
  const type = notification.type;

  if (type === "new_match" || type === "new_message") {
    if (!notification.match_id) {
      navigate("messages");
      showToast("This conversation link is no longer available.");
      return;
    }
    navigate("messages");
    await loadMatchedConversations(user);

    const { data: match, error: matchError } = await supabase
      .from("matches")
      .select("id,user_a,user_b")
      .eq("id", notification.match_id)
      .maybeSingle();
    if (matchError) throw matchError;
    if (!match) {
      showToast("This match is no longer available.");
      return;
    }

    const otherUserId = match.user_a === user.id ? match.user_b : match.user_a;
    const { data: blocked, error: blockError } = await supabase.rpc("are_users_blocked", {
      user_one: user.id,
      user_two: otherUserId
    });
    if (blockError) throw blockError;
    if (blocked) {
      showToast("This conversation is unavailable.");
      return;
    }

    let { data: conversation, error: conversationError } = await supabase
      .from("conversations")
      .select("id")
      .eq("match_id", match.id)
      .maybeSingle();
    if (conversationError) throw conversationError;
    if (!conversation) {
      await loadMatchedConversations(user);
      const retry = await supabase.from("conversations").select("id").eq("match_id", match.id).maybeSingle();
      if (retry.error) throw retry.error;
      conversation = retry.data;
    }
    if (!conversation) {
      showToast("The conversation is not available yet.");
      return;
    }

    const { data: profile, error: profileError } = await supabase
      .from("profiles")
      .select("display_name,username,avatar_url")
      .eq("id", otherUserId)
      .maybeSingle();
    if (profileError) throw profileError;
    const memberName = profile?.display_name || profile?.username || "Amora member";
    await openConversation(conversation.id, memberName, user, profile?.avatar_url || "");
    return;
  }

  if (type === "moment_like" || type === "moment_comment") {
    navigate("moments");
    await loadMoments(user);
    const target = [...document.querySelectorAll("[data-moment-id]")]
      .find(element => element.dataset.momentId === notification.moment_id);
    if (target) target.scrollIntoView({ behavior: "smooth", block: "center" });
    else showToast("That Moment is no longer available.");
    return;
  }

  if (type === "community_post") {
    navigate("connect");
    await loadSocialHub(user);
    const target = [...document.querySelectorAll("[data-community-id]")]
      .find(element => element.dataset.communityId === notification.community_id);
    if (target) target.scrollIntoView({ behavior: "smooth", block: "center" });
    else showToast("That community is no longer available.");
    return;
  }

  if (type === "event_rsvp" || type === "event_cancelled") {
    navigate("connect");
    await loadSocialHub(user);
    const target = [...document.querySelectorAll("[data-event-id]")]
      .find(element => element.dataset.eventId === notification.event_id);
    if (target) target.scrollIntoView({ behavior: "smooth", block: "center" });
    else showToast("That event is no longer available.");
    return;
  }

  if (type === "music_share") {
    navigate("connect");
    await loadSocialHub(user);
    const target = [...document.querySelectorAll("[data-music-share-id]")]
      .find(element => element.dataset.musicShareId === notification.music_share_id);
    if (target) target.scrollIntoView({ behavior: "smooth", block: "center" });
    else showToast("That music share is no longer available.");
    return;
  }

  navigate("notifications");
  showToast("This notification does not have a destination yet.");
}

async function handleNotificationDeepLink(user) {
  if (!user || !supabase) return false;
  const currentUrl = new URL(window.location.href);
  const notificationId = currentUrl.searchParams.get("amoraNotificationId");
  const fallbackPage = currentUrl.searchParams.get("amoraPage");
  if (!notificationId) {
    if (["messages","moments","connect","notifications"].includes(fallbackPage)) navigate(fallbackPage);
    return false;
  }

  currentUrl.searchParams.delete("amoraNotificationId");
  currentUrl.searchParams.delete("amoraPage");
  window.history.replaceState({}, "", currentUrl.pathname + currentUrl.search + currentUrl.hash);

  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(notificationId)) {
    navigate("notifications");
    showToast("This notification link is invalid.");
    return false;
  }

  const { data: notification, error } = await supabase
    .from("notifications")
    .select("id,user_id,type,title,body,created_at,read_at,match_id,moment_id,community_id,event_id,music_share_id")
    .eq("id", notificationId)
    .eq("user_id", user.id)
    .maybeSingle();
  if (error) throw error;
  if (!notification) {
    navigate("notifications");
    showToast("This notification is no longer available.");
    return false;
  }

  if (!notification.read_at) {
    const { error: readError } = await supabase
      .from("notifications")
      .update({ read_at: new Date().toISOString() })
      .eq("id", notification.id)
      .eq("user_id", user.id);
    if (!readError) await loadMemberDashboard(user);
  }

  await openNotificationTarget(notification, user);
  return true;
}

let notificationHistoryOffset = 0;
const notificationHistoryPageSize = 20;

async function loadNotifications(user, append = false) {
  const list = document.getElementById("notificationsList");

  if (!list || !user || !supabase) return;

  const olderButton = document.getElementById("loadOlderNotifications");
  if (!append) {
    notificationHistoryOffset = 0;
    list.replaceChildren();
  }
  if (olderButton) olderButton.disabled = true;

  const { data, error } = await supabase
    .from("notifications")
    .select("id,type,title,body,created_at,read_at,match_id,moment_id,community_id,event_id,music_share_id")
    .eq("user_id", user.id)
    .order("created_at", { ascending: false })
    .range(notificationHistoryOffset, notificationHistoryOffset + notificationHistoryPageSize - 1);

  if (error) {
    console.error("Notifications error:", error);
    showToast("Could not load notifications.");
    if (olderButton) olderButton.disabled = false;
    return;
  }

  if (!data || data.length === 0) {
    if (!append) list.textContent = "You have no notifications yet.";
    if (olderButton) olderButton.hidden = true;
    return;
  }

  notificationHistoryOffset += data.length;
  if (olderButton) {
    olderButton.hidden = data.length < notificationHistoryPageSize;
    olderButton.disabled = false;
  }

  data.forEach(notification => {
    const item = document.createElement("article");
    item.className = notification.read_at ? "notification-item is-read" : "notification-item is-unread";

    const title = document.createElement("h4");
    title.textContent = notification.title;

    const body = document.createElement("p");
    body.textContent = notification.body;

    const date = document.createElement("small");
    date.textContent = new Date(
      notification.created_at
    ).toLocaleString();

    item.append(title, body, date);

    const openButton = document.createElement("button");
    openButton.type = "button";
    openButton.className = "btn primary";
    openButton.textContent = "Open";
    openButton.addEventListener("click", async () => {
      openButton.disabled = true;
      try {
        if (!notification.read_at) {
          const { error: readError } = await supabase
            .from("notifications")
            .update({ read_at: new Date().toISOString() })
            .eq("id", notification.id)
            .eq("user_id", user.id);
          if (readError) throw readError;
          notification.read_at = new Date().toISOString();
          item.classList.remove("is-unread");
          item.classList.add("is-read");
          await loadMemberDashboard(user);
        }
        await openNotificationTarget(notification, user);
      } catch (error) {
        showToast(error.message || "Could not open this notification.");
      } finally {
        openButton.disabled = false;
      }
    });
    item.append(openButton);

    if (!notification.read_at) {
      const button = document.createElement("button");
      button.type = "button";
      button.className = "btn secondary";
      button.textContent = "Mark as read";

      button.addEventListener("click", async () => {
        const { error } = await supabase
          .from("notifications")
          .update({ read_at: new Date().toISOString() })
          .eq("id", notification.id)
          .eq("user_id", user.id);

        if (error) {
          showToast("Could not mark notification as read.");
          return;
        }

        await loadNotifications(user);
        await loadMemberDashboard(user);
      });

      item.append(button);
    }

    list.append(item);
  });
}

const messagePreferencesForm = document.getElementById("messagePreferencesForm");
messagePreferencesForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) { showToast("Please wait while Amora connects."); return; }
  const button = messagePreferencesForm.querySelector('button[type="submit"]');
  if (button) { button.disabled = true; button.textContent = "Saving..."; }
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in before saving messaging preferences.");
    const { error } = await supabase.from("member_message_preferences").upsert({
      user_id: user.id,
      share_read_receipts: document.getElementById("shareReadReceipts").checked,
      updated_at: new Date().toISOString()
    }, { onConflict: "user_id" });
    if (error) throw error;
    await loadMessagePreferences(user);
    showToast("Messaging preferences saved.");
  } catch (error) {
    showToast(error.message || "Could not save messaging preferences.");
  } finally {
    if (button) { button.disabled = false; button.textContent = "Save messaging preferences"; }
  }
});

const notificationPreferencesForm = document.getElementById("notificationPreferencesForm");
notificationPreferencesForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) {
    showToast("Please wait while Amora connects.");
    return;
  }
  const button = notificationPreferencesForm.querySelector('button[type="submit"]');
  if (button) { button.disabled = true; button.textContent = "Saving preferences..."; }
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in before saving notification preferences.");
    const quietStart = document.getElementById("notifyQuietStart").value;
    const quietEnd = document.getElementById("notifyQuietEnd").value;
    const quietEnabled = document.getElementById("notifyQuietHours").checked;
    const timezone = document.getElementById("notifyTimezone").value.trim() || "UTC";
    if (quietEnabled && (!quietStart || !quietEnd || quietStart === quietEnd)) {
      throw new Error("Choose different start and end times for quiet hours.");
    }
    if (timezone.length > 64) throw new Error("Timezone must be 64 characters or fewer.");
    try {
      new Intl.DateTimeFormat("en-US", { timeZone: timezone });
    } catch {
      throw new Error("Enter a valid timezone, such as Africa/Nairobi.");
    }
    const updates = {
      user_id: user.id,
      likes_matches: document.getElementById("notifyLikesMatches").checked,
      messages: document.getElementById("notifyMessages").checked,
      moments: document.getElementById("notifyMoments").checked,
      community_activity: document.getElementById("notifyCommunity").checked,
      music_discovery: document.getElementById("notifyMusic").checked,
      quiet_hours_enabled: quietEnabled,
      quiet_hours_start: quietStart || "22:00",
      quiet_hours_end: quietEnd || "08:00",
      quiet_hours_timezone: timezone,
      updated_at: new Date().toISOString()
    };
    const { error } = await supabase.from("member_notification_preferences").upsert(updates,{onConflict:"user_id"});
    if (error) throw error;
    await loadNotificationPreferences(user);
    showToast("Your notification preferences have been saved.");
  } catch (error) {
    showToast(error.message || "Could not save notification preferences.");
  } finally {
    if (button) { button.disabled = false; button.textContent = "Save notification preferences"; }
  }
});

document.getElementById("loadOlderNotifications")?.addEventListener("click", async event => {
  const button = event.currentTarget;
  if (!authReady || !supabase) {
    showToast("Please wait while Amora connects.");
    return;
  }
  button.disabled = true;
  try {
    const { data: { user }, error } = await supabase.auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Please log in to load older notifications.");
    await loadNotifications(user, true);
  } catch (error) {
    showToast(error.message || "Could not load older notifications.");
    button.disabled = false;
  }
});

document.getElementById("markAllNotificationsRead")?.addEventListener("click", async event => {
  const button = event.currentTarget;
  if (!authReady || !supabase) {
    showToast("Please wait while Amora connects.");
    return;
  }
  button.disabled = true;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in to update notifications.");
    const { error } = await supabase.from("notifications")
      .update({ read_at: new Date().toISOString() })
      .eq("user_id", user.id)
      .is("read_at", null);
    if (error) throw error;
    await loadNotifications(user);
    await loadMemberDashboard(user);
    showToast("All notifications marked as read.");
  } catch (error) {
    showToast(error.message || "Could not update notifications.");
  } finally {
    button.disabled = false;
  }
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
let momentHistoryCursor = null;
let momentHistoryLoading = false;
const momentHistoryPageSize = 30;

async function loadMoments(user, options = {}) {
  const loadOlder = options.older === true;
  const olderButton = document.getElementById("loadOlderMomentsButton");
  if (loadOlder && (!momentHistoryCursor || momentHistoryLoading)) return;
  momentHistoryLoading = loadOlder;

  window.amoraCurrentUserId = user?.id || null;
  const feed = document.getElementById("momentsFeed");
  const status = document.getElementById("momentsStatus");

  if (!feed || !status) return;

  if (!loadOlder) {
    momentHistoryCursor = null;
    feed.replaceChildren();
  }
  if (olderButton) olderButton.disabled = true;

  if (!user) {
    if (olderButton) olderButton.hidden = true;
    status.textContent = "Log in to view and share Moments.";
    return;
  }

  status.textContent = "Loading Moments…";

  try {
    let momentsQuery = supabase
      .from("moments")
      .select("id, user_id, media_path, media_type, caption, created_at")
      .order("created_at", { ascending: false })
      .order("id", { ascending: false })
      .eq("moderation_status", "approved")
      .gt("expires_at", new Date().toISOString())
      .limit(momentHistoryPageSize);
    if (loadOlder && momentHistoryCursor) {
      momentsQuery = momentsQuery.or(
        `created_at.lt.${momentHistoryCursor.created_at},and(created_at.eq.${momentHistoryCursor.created_at},id.lt.${momentHistoryCursor.id})`
      );
    }
    const { data: moments, error } = await momentsQuery;
    if (error) throw error;

    if (!moments || moments.length === 0) {
      if (!loadOlder) status.textContent = "No Moments yet. Be the first to share one!";
      if (olderButton) olderButton.hidden = true;
      return;
    }

    const oldestMoment = moments[moments.length - 1];
    momentHistoryCursor = { created_at: oldestMoment.created_at, id: oldestMoment.id };
    if (olderButton) {
      olderButton.hidden = moments.length < momentHistoryPageSize;
      olderButton.disabled = false;
    }

    const authorIds = [...new Set(moments.map(moment => moment.user_id))];
    const { data: authorProfiles, error: authorProfilesError } = await supabase
      .from("profiles")
      .select("id, display_name, username, avatar_url, bio, country")
      .in("id", authorIds);
    if (authorProfilesError) throw authorProfilesError;
    const authorProfileMap = new Map((authorProfiles || []).map(profile => [profile.id, profile]));

    for (const moment of moments) {
      const { data: signed, error: urlError } = await supabase.storage
        .from("moments")
        .createSignedUrl(moment.media_path, 3600);

      if (urlError) {
        console.error("Moment media error:", urlError);
        continue;
      }

      const card = document.createElement("article");
      card.className = "moment-card";
      card.dataset.momentId = moment.id;
      card.dataset.mediaType = moment.media_type;
      card.dataset.userId = moment.user_id;

      const authorProfile = authorProfileMap.get(moment.user_id);
      const authorButton = document.createElement("button");
      authorButton.type = "button";
      authorButton.className = "moment-author-link";
      const authorAvatar = document.createElement(authorProfile?.avatar_url ? "img" : "span");
      authorAvatar.className = "moment-author-avatar";
      if (authorProfile?.avatar_url) {
        authorAvatar.src = authorProfile.avatar_url;
        authorAvatar.alt = "";
        authorAvatar.loading = "lazy";
      } else {
        authorAvatar.textContent = (authorProfile?.display_name || authorProfile?.username || "A").charAt(0).toUpperCase();
      }
      const authorName = document.createElement("strong");
      authorName.textContent = authorProfile?.display_name || authorProfile?.username || "Amora member";
      authorButton.append(authorAvatar, authorName);
      if (authorProfile) authorButton.addEventListener("click", () => openMomentMemberProfile(authorProfile));
      else authorButton.disabled = true;
      card.append(authorButton);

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
      card.append(date);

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
      const { error: mediaDeleteError } = await supabase.storage
        .from("moments")
        .remove([moment.media_path]);
      if (mediaDeleteError) throw mediaDeleteError;

      const { error } = await supabase
        .from("moments")
        .delete()
        .eq("id", moment.id)
        .eq("user_id", user.id);
      if (error) throw error;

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
        .eq("moderation_status", "approved")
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
  if (comment.user_id === user.id) {
    const deleteCommentButton = document.createElement("button");
    deleteCommentButton.type = "button";
    deleteCommentButton.className = "moment-comment-delete";
    deleteCommentButton.textContent = "Delete";
    deleteCommentButton.addEventListener("click", async () => {
      deleteCommentButton.disabled = true;
      try {
        const { data: deleted, error: deleteError } = await supabase.rpc("delete_own_moment_comment", {
          p_comment_id: comment.id
        });
        if (deleteError) throw deleteError;
        if (deleted !== true) throw new Error("This comment is no longer available to delete.");
        showToast("Your comment was deleted.");
        await loadMoments(user);
      } catch (error) {
        showToast(error.message || "Could not delete this comment.");
        deleteCommentButton.disabled = false;
      }
    });
    item.append(deleteCommentButton);
  }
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
      const activeMomentFilter = document.querySelector("[data-moment-filter].active")?.dataset.momentFilter || "all";
      const isMine = moment.user_id === user.id;
      card.hidden = !(
        activeMomentFilter === "all" ||
        (activeMomentFilter === "image" && moment.media_type === "image") ||
        (activeMomentFilter === "video" && moment.media_type === "video") ||
        (activeMomentFilter === "mine" && isMine)
      );
      feed.append(card);
    }

    status.textContent = "Latest Amora Moments";

  } catch (error) {
    console.error("Moments feed error:", error);
    status.textContent = "Could not load Moments. Please try again.";
  } finally {
    momentHistoryLoading = false;
    if (olderButton && !olderButton.hidden) olderButton.disabled = false;
  }
}
document.getElementById("loadOlderMomentsButton")?.addEventListener("click", async () => {
  if (!supabase) return;
  const { data: { user }, error } = await supabase.auth.getUser();
  if (error || !user) {
    showToast("Please log in again to load older Moments.");
    return;
  }
  await loadMoments(user, { older: true });
});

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

function getOwnedAvatarObjectPath(avatarUrl, userId) {
  if (!avatarUrl || !userId) return null;
  try {
    const parsed = new URL(avatarUrl);
    const marker = "/storage/v1/object/public/avatars/";
    const markerIndex = parsed.pathname.indexOf(marker);
    if (markerIndex < 0) return null;
    const objectPath = decodeURIComponent(parsed.pathname.slice(markerIndex + marker.length));
    return objectPath.startsWith(userId + "/") ? objectPath : null;
  } catch {
    return null;
  }
}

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
  updateProfileCompletionGuidance();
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

  let uploadedAvatarPath = null;
  let previousAvatarPath = null;
  let profileSaved = false;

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
    previousAvatarPath = getOwnedAvatarObjectPath(avatarUrl, user.id);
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
      uploadedAvatarPath = filePath;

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
      incognito_enabled: document.getElementById("profileIncognito")?.checked === true,
      avatar_url: avatarUrl
    };

    const { data: savedProfile, error: saveError } = await supabase
      .from("profiles")
      .update(updates)
      .eq("id", user.id)
      .select("display_name, username, bio, country, visibility, is_discoverable, incognito_enabled, avatar_url")
      .single();

    if (saveError) {
      if (saveError.code === "23505") {
        throw new Error("That username is already taken. Please choose another.");
      }
      throw saveError;
    }

    if (!savedProfile) {
      throw new Error("Amora could not confirm the saved profile. Please try again.");
    }

    profileSaved = true;
    if (profilePhotoPreviewUrl) {
      URL.revokeObjectURL(profilePhotoPreviewUrl);
      profilePhotoPreviewUrl = null;
    }
    if (previousAvatarPath && previousAvatarPath !== uploadedAvatarPath) {
      const { error: oldPhotoDeleteError } = await supabase.storage
        .from("avatars")
        .remove([previousAvatarPath]);
      if (oldPhotoDeleteError) {
        console.warn("Could not remove the previous profile photo:", oldPhotoDeleteError);
      }
    }

    await loadMyProfile(user);
    await loadMemberDashboard(user);
    await loadDiscover(user);

    if (photo && profilePhotoInput) profilePhotoInput.value = "";

    showToast("Your Amora profile has been saved!");
  } catch (error) {
    if (uploadedAvatarPath && !profileSaved) {
      const { error: cleanupError } = await supabase.storage
        .from("avatars")
        .remove([uploadedAvatarPath]);
      if (cleanupError) console.warn("Could not clean up the unused profile photo:", cleanupError);
    }
    console.error("Profile saving error:", error);
    showToast(error.message || "Could not save your profile.");
  } finally {
    if (saveButton) {
      saveButton.disabled = false;
      saveButton.textContent = originalButtonText;
    }
  }
});
const profileGalleryForm = document.getElementById("profileGalleryForm");
profileGalleryForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) {
    showToast("Please wait while Amora connects.");
    return;
  }

  const button = profileGalleryForm.querySelector('button[type="submit"]');
  const fileInput = document.getElementById("profileGalleryFiles");
  const captionInput = document.getElementById("profileGalleryCaption");
  const files = Array.from(fileInput?.files || []);
  if (!files.length) {
    showToast("Choose at least one photo to add.");
    return;
  }

  if (button) {
    button.disabled = true;
    button.textContent = "Adding photos...";
  }

  let galleryOwner = null;
  let uploadedCount = 0;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in before adding gallery photos.");
    galleryOwner = user;

    const { data: existing, error: existingError } = await supabase
      .from("member_profile_gallery")
      .select("id")
      .eq("user_id", user.id);
    if (existingError) throw existingError;

    const currentCount = (existing || []).length;
    const remaining = 6 - currentCount;
    if (remaining <= 0 || files.length > remaining) {
      throw new Error("Your profile gallery can contain up to six photos.");
    }

    const caption = String(captionInput?.value || "").trim().slice(0, 120);
    for (let index = 0; index < files.length; index += 1) {
      const file = files[index];
      if (!["image/jpeg", "image/png", "image/webp"].includes(file.type)) {
        throw new Error("Gallery photos must be JPG, PNG or WEBP images.");
      }
      if (file.size > 10 * 1024 * 1024) {
        throw new Error("Each gallery photo must be 10 MB or smaller.");
      }

      const extension = file.type === "image/jpeg" ? "jpg" : file.type.split("/")[1];
      const storagePath = user.id + "/gallery-" + crypto.randomUUID() + "." + extension;
      const { error: uploadError } = await supabase.storage
        .from("profile-media")
        .upload(storagePath, file, {
          upsert: false,
          contentType: file.type
        });
      if (uploadError) throw uploadError;

      const { data: publicUrl } = supabase.storage
        .from("profile-media")
        .getPublicUrl(storagePath);

      const { error: insertError } = await supabase
        .from("member_profile_gallery")
        .insert({
          user_id: user.id,
          storage_path: storagePath,
          public_url: null,
          caption,
          position: currentCount + index
        });

      if (insertError) {
        const { error: cleanupError } = await supabase.storage.from("profile-media").remove([storagePath]);
        if (cleanupError) console.warn("Could not clean up an unlinked gallery upload:", cleanupError);
        throw insertError;
      }
      uploadedCount += 1;
    }

    profileGalleryForm.reset();
    await loadProfileGallery(user);
    showToast(files.length === 1 ? "Photo added to your gallery." : "Photos added to your gallery.");
  } catch (error) {
    if (galleryOwner && uploadedCount > 0) await loadProfileGallery(galleryOwner);
    console.error("Profile gallery upload error:", error);
    showToast(uploadedCount
      ? uploadedCount + " photo(s) added. The remaining upload could not be completed."
      : (error.message || "Could not add your gallery photos."));
  } finally {
    if (button) {
      button.disabled = false;
      button.textContent = "Add to gallery";
    }
  }
});

const profileDetailsForm = document.getElementById("profileDetailsForm");
profileDetailsForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) {
    showToast("Please wait while Amora connects.");
    return;
  }

  const button = profileDetailsForm.querySelector('button[type="submit"]');
  if (button) {
    button.disabled = true;
    button.textContent = "Saving details...";
  }

  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in before saving profile details.");

    const languages = [...new Set(
      String(document.getElementById("profileLanguages").value || "")
        .split(",")
        .map(value => value.trim())
        .filter(Boolean)
        .map(value => value.slice(0, 40))
    )];
    if (languages.length > 10) throw new Error("You can list up to 10 languages.");

    const updates = {
      user_id: user.id,
      favorite_music: document.getElementById("profileFavoriteMusic").value.trim(),
      education: document.getElementById("profileEducation").value.trim(),
      occupation: document.getElementById("profileOccupation").value.trim(),
      languages,
      prompt_one: document.getElementById("profilePromptOne").value.trim(),
      prompt_one_answer: document.getElementById("profilePromptOneAnswer").value.trim(),
      prompt_two: document.getElementById("profilePromptTwo").value.trim(),
      prompt_two_answer: document.getElementById("profilePromptTwoAnswer").value.trim(),
      updated_at: new Date().toISOString()
    };
    if (updates.favorite_music.length > 80 || updates.education.length > 100 || updates.occupation.length > 100 ||
        updates.prompt_one.length > 80 || updates.prompt_two.length > 80 ||
        updates.prompt_one_answer.length > 180 || updates.prompt_two_answer.length > 180) {
      throw new Error("One or more profile details are longer than allowed.");
    }

    const { error } = await supabase
      .from("member_profile_public_details")
      .upsert(updates, { onConflict: "user_id" });
    if (error) throw error;

    await loadMyPublicProfileDetails(user);
    showToast("Your profile details have been saved.");
  } catch (error) {
    console.error("Profile details save error:", error);
    showToast(error.message || "Could not save your profile details.");
  } finally {
    if (button) {
      button.disabled = false;
      button.textContent = "Save profile details";
    }
  }
});

const datingPreferencesForm = document.getElementById("datingPreferencesForm");
datingPreferencesForm?.addEventListener("submit", async event => {
  event.preventDefault();
  if (!authReady || !supabase) { showToast("Please wait while Amora connects."); return; }
  const button = datingPreferencesForm.querySelector('button[type="submit"]');
  if (button) { button.disabled = true; button.textContent = "Saving preferences..."; }
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please log in before saving dating preferences.");
    const preferredGenders = [...datingPreferencesForm.querySelectorAll('input[name="preferred_gender"]:checked')].map(input => input.value);
    const preferredIntentions = [...datingPreferencesForm.querySelectorAll('input[name="preferred_intention"]:checked')].map(input => input.value);
    if (!preferredGenders.length) throw new Error("Choose at least one gender preference.");
    if (!preferredIntentions.length) throw new Error("Choose at least one relationship intention.");
    const minAge = Number(document.getElementById("datingMinAge").value);
    const maxAge = Number(document.getElementById("datingMaxAge").value);
    if (!Number.isInteger(minAge) || !Number.isInteger(maxAge) || minAge < 18 || maxAge > 99 || minAge > maxAge) throw new Error("Choose a valid age range from 18 to 99.");
    const distanceValue = document.getElementById("datingMaxDistance").value.trim();
    const maxDistance = distanceValue ? Number(distanceValue) : null;
    if (maxDistance !== null && (!Number.isInteger(maxDistance) || maxDistance < 1 || maxDistance > 5000)) throw new Error("Maximum distance must be between 1 and 5,000 km.");
    const parseTags = (value, limit, label) => {
      const values = [...new Set(value.split(",").map(item => item.trim().toLowerCase()).filter(Boolean))];
      if (values.length > limit) throw new Error("Choose up to " + limit + " " + label + ".");
      return values;
    };
    const interests = parseTags(document.getElementById("datingInterests").value, 12, "interests");
    const lifestyleTags = parseTags(document.getElementById("datingLifestyleTags").value, 8, "lifestyle tags");
    const personalityAnswers = {};
    const answerFields = {weekend:"personalityWeekend",communication:"personalityCommunication",first_date:"personalityFirstDate",pace:"personalityPace"};
    Object.entries(answerFields).forEach(([key,id]) => { const value=document.getElementById(id).value; if(value) personalityAnswers[key]=value; });
    const updates = {
      user_id:user.id,
      gender:document.getElementById("datingGender").value || null,
      relationship_intention:document.getElementById("datingIntention").value || null,
      preferred_genders:preferredGenders,
      preferred_intentions:preferredIntentions,
      preferred_min_age:minAge,
      preferred_max_age:maxAge,
      preferred_max_distance_km:maxDistance,
      interests,
      lifestyle_tags:lifestyleTags,
      personality_answers:personalityAnswers,
      updated_at:new Date().toISOString()
    };
    const { error } = await supabase.from("member_match_profiles").upsert(updates,{onConflict:"user_id"});
    if (error) throw error;
    await loadDatingPreferences(user);
    showToast("Your dating preferences have been saved.");
  } catch (error) {
    console.error("Dating preference save error:",error);
    showToast(error.message || "Could not save dating preferences.");
  } finally {
    if (button) { button.disabled=false; button.textContent="Save dating preferences"; }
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
// SUPABASE AUTHENTICATION
async function startAuth() {
  try {
    const { createClient } = await import(
      "https://esm.sh/@supabase/supabase-js@2.57.0"
    );

    supabase = createClient(
      "https://jxhisqoyacqxpgcadsom.supabase.co",
      "sb_publishable_hPM8mdZQtjcGOGecYbu6PA_QEfFuqws",
      {
        auth: {
          persistSession: true,
          autoRefreshToken: true,
          detectSessionInUrl: true
        }
      }
    );

    authReady = true;

    const {
      data: { session }
    } = await supabase.auth.getSession();

    updateAmoraAccess(session?.user || null);
    updateAccountSessionStatus(session?.user || null);
    const recoveryLink = /(?:^|[&#])type=recovery(?:&|$)/i.test(window.location.hash) ||
      new URLSearchParams(window.location.search).get("type") === "recovery";
    if (recoveryLink && session?.user) navigate("reset-password");
    let savedPage = "home";
    try {
      savedPage = localStorage.getItem("amoraLastPage") || "home";
    } catch (error) {
      console.warn("Could not restore the last Amora page.", error);
    }
    const memberPublicPages = ["home", "login", "signup"];
    const pendingPaymentReference = localStorage.getItem("amoraPaymentReference");
    const pageToRestore = recoveryLink && session?.user
      ? "reset-password"
      : pendingPaymentReference && session?.user
        ? "payment-status"
        : pendingPaymentReference
          ? "login"
          : session?.user
            ? (memberPublicPages.includes(savedPage) ? "discover" : savedPage)
            : (memberPublicPages.includes(savedPage) ? savedPage : "home");
    navigate(pageToRestore);
    if (session?.user && pendingPaymentReference && !recoveryLink) {
      await loadPaymentStatus(session.user);
    }
    if (session?.user) {
      showToast("You're signed in to Amora.");
    }

    await loadDiscover(session?.user || null);
    if (session?.user) {
  await startPresence(session.user);
    }
    await loadMemberDashboard(session?.user || null);
    if (session?.user) {
  await loadMatchedConversations(session.user);
    }
    await loadMyProfile(session?.user || null);
    await loadProfileSkins(session?.user || null);
    await loadMoments(session?.user || null);
    if (session?.user) {
      await refreshPushControls(session.user);
      await syncPushSubscription(session.user);
      await handleNotificationDeepLink(session.user);
    }
    await verifyMembershipPayment();

    supabase.auth.onAuthStateChange((event, sessionNow) => {
      updateAccountSessionStatus(sessionNow?.user || null);
      if (event === "SIGNED_OUT") {
        updateAmoraAccess(null);
        const adminNav = document.getElementById("adminNavLink");
        if (adminNav) adminNav.hidden = true;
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
        activeConversationId = null;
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

      if (event === "SIGNED_IN" && sessionNow?.user) {
        updateAmoraAccess(sessionNow.user);
        navigate("discover");
        startPresence(sessionNow.user);
        showToast("Welcome to Amora.");
        loadDiscover(sessionNow.user);
        loadMyProfile(sessionNow.user);
        loadMemberDashboard(sessionNow.user);
        loadMatchedConversations(sessionNow.user);
        loadSocialHub(sessionNow.user);
        loadAdminDashboard(sessionNow.user);
        loadProfileSkins(sessionNow.user);
        loadMoments(sessionNow.user);
        void refreshPushControls(sessionNow.user);
        void syncPushSubscription(sessionNow.user);
        void handleNotificationDeepLink(sessionNow.user);
      }

      if (event === "PASSWORD_RECOVERY" && sessionNow?.user) {
        updateAmoraAccess(sessionNow.user);
        navigate("reset-password");
        showToast("Choose a new password for your Amora account.");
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

  if (password.length < 8) {
    showToast("Your password must contain at least 8 characters.");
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
    const { data, error } = await supabase.auth.signInWithPassword({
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
    } else if (localStorage.getItem("amoraPaymentReference")) {
      navigate("payment-status");
      await loadPaymentStatus(data.user);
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

// RESEND EMAIL CONFIRMATION — uses the current Amora page as the verified return URL.
const resendConfirmationButton = document.getElementById("resendConfirmationButton");
resendConfirmationButton?.addEventListener("click", async () => {
  const email = String(loginForm?.elements?.email?.value || "").trim();
  if (!email) {
    showToast("Enter your email address above first.");
    loginForm?.elements?.email?.focus();
    return;
  }
  if (!authReady || !supabase) {
    showToast("Amora is still connecting securely. Try again in a moment.");
    return;
  }
  resendConfirmationButton.disabled = true;
  try {
    const { error } = await supabase.auth.resend({
      type: "signup",
      email,
      options: { emailRedirectTo: window.location.origin + window.location.pathname }
    });
    if (error) throw error;
    showToast("If this account still needs confirmation, a fresh email link has been sent.");
  } catch (error) {
    showToast(error.message || "We couldn't resend the confirmation email.");
  } finally {
    resendConfirmationButton.disabled = false;
  }
});

// PASSWORD RECOVERY
const forgotPasswordButton = document.getElementById("forgotPasswordButton");
forgotPasswordButton?.addEventListener("click", async () => {
  const email = String(loginForm?.elements?.email?.value || "").trim();
  if (!email) {
    showToast("Enter your account email first.");
    loginForm?.elements?.email?.focus();
    return;
  }
  if (!authReady || !supabase) {
    showToast("Amora is still connecting securely. Try again in a moment.");
    return;
  }
  forgotPasswordButton.disabled = true;
  try {
    const { error } = await supabase.auth.resetPasswordForEmail(email, {
      redirectTo: window.location.origin + window.location.pathname
    });
    if (error) throw error;
    showToast("If the account exists, a password reset link will be sent to that email.");
  } catch (error) {
    showToast(error.message || "We couldn't send a password reset email.");
  } finally {
    forgotPasswordButton.disabled = false;
  }
});

async function saveNewPassword(form, button) {
  const values = new FormData(form);
  const password = String(values.get("new_password") || "");
  const confirmation = String(values.get("confirm_password") || "");
  if (password.length < 8) {
    showToast("Your new password must contain at least 8 characters.");
    return false;
  }
  if (password !== confirmation) {
    showToast("The new passwords do not match.");
    return false;
  }
  if (!authReady || !supabase) {
    showToast("Amora is still connecting securely. Try again in a moment.");
    return false;
  }
  if (button) button.disabled = true;
  try {
    const { error } = await supabase.auth.updateUser({ password });
    if (error) throw error;
    form.reset();
    showToast("Your Amora password has been updated.");
    return true;
  } catch (error) {
    showToast(error.message || "We couldn't update your password.");
    return false;
  } finally {
    if (button) button.disabled = false;
  }
}

const passwordRecoveryForm = document.getElementById("passwordRecoveryForm");
passwordRecoveryForm?.addEventListener("submit", async event => {
  event.preventDefault();
  const saved = await saveNewPassword(
    passwordRecoveryForm,
    passwordRecoveryForm.querySelector('button[type="submit"]')
  );
  if (saved) navigate("discover");
});

const changePasswordForm = document.getElementById("changePasswordForm");
changePasswordForm?.addEventListener("submit", async event => {
  event.preventDefault();
  const saved = await saveNewPassword(
    changePasswordForm,
    changePasswordForm.querySelector('button[type="submit"]')
  );
  if (saved) showToast("Password changed successfully.");
});

const changeEmailForm = document.getElementById("changeEmailForm");
changeEmailForm?.addEventListener("submit", async event => {
  event.preventDefault();
  const button = changeEmailForm.querySelector('button[type="submit"]');
  const email = String(new FormData(changeEmailForm).get("email") || "").trim();
  if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    showToast("Enter a valid email address.");
    return;
  }
  if (!authReady || !supabase) {
    showToast("Amora is still connecting securely. Try again in a moment.");
    return;
  }
  if (button) button.disabled = true;
  try {
    const { error } = await supabase.auth.updateUser(
      { email },
      { emailRedirectTo: window.location.origin + window.location.pathname }
    );
    if (error) throw error;
    changeEmailForm.reset();
    showToast("Check your email inboxes to confirm the address change.");
  } catch (error) {
    showToast(error.message || "We couldn't update your email address.");
  } finally {
    if (button) button.disabled = false;
  }
});

const signOutAllSessionsButton = document.getElementById("signOutAllSessionsButton");
signOutAllSessionsButton?.addEventListener("click", async () => {
  if (!authReady || !supabase) {
    showToast("Amora is still connecting securely. Try again in a moment.");
    return;
  }
  signOutAllSessionsButton.disabled = true;
  try {
    const { error } = await supabase.auth.signOut({ scope: "global" });
    if (error) throw error;
    showToast("You've been signed out of all Amora sessions.");
  } catch (error) {
    showToast(error.message || "We couldn't sign out your other sessions.");
  } finally {
    signOutAllSessionsButton.disabled = false;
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
     .register("./service-worker.js?v=58") 
      .catch(() => {});
  });
}

// AMORA APPEARANCE: only Light and Dark modes
function applyAmoraTheme(theme, persist = true) {
  const selected = theme === "light" ? "light" : "dark";
  document.documentElement.setAttribute("data-amora-theme", selected);
  document.querySelectorAll("[data-amora-theme]").forEach(button => {
    if (button.tagName !== "BUTTON") return;
    const active = button.dataset.amoraTheme === selected;
    button.setAttribute("aria-pressed", String(active));
    button.classList.toggle("is-selected", active);
  });
  const themeColor = document.querySelector('meta[name="theme-color"]');
  if (themeColor) themeColor.content = selected === "light" ? "#f7f5fb" : "#171126";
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
  let saved = "dark";
  try { saved = localStorage.getItem("amoraTheme") || "dark"; }
  catch (error) { console.warn("Could not read Amora appearance.", error); }
  applyAmoraTheme(saved, false);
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
