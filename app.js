
const pages = [...document.querySelectorAll(".page")];
const nav = document.getElementById("mainNav");
const menuToggle = document.getElementById("menuToggle");
const toast = document.getElementById("toast");
let amoraAuthenticated = false;
let amoraPreviewMode = false;
let amoraIsAdmin = false;
let amoraCanViewAnalytics = false;
let amoraCanReviewReports = false;
let amoraCanHandleSupport = false;
let amoraActivityHeartbeat = null;

function updateAmoraAccess(user) {
  amoraAuthenticated = !!user || amoraPreviewMode;
  if (!amoraAuthenticated) amoraIsAdmin = false;
  const memberQuickNav = document.querySelector(".global-feature-nav");
  if (memberQuickNav) memberQuickNav.hidden = !amoraAuthenticated;
  document.querySelectorAll("#mainNav [data-page]").forEach(control => {
    if (control.dataset.adminOnly === "true") {
      control.hidden = !amoraAuthenticated || !(amoraIsAdmin || amoraCanViewAnalytics || amoraCanReviewReports || amoraCanHandleSupport);
      return;
    }
    const page = control.dataset.page;
    const publicNav = ["home", "login", "signup"].includes(page);
    control.hidden = amoraAuthenticated ? publicNav : !publicNav;
  });
  document.querySelectorAll("[data-page]").forEach(control => {
    if (control.closest("#mainNav") || control.classList.contains("brand")) return;
    if (control.dataset.adminOnly === "true") {
      control.hidden = !amoraAuthenticated || !(amoraIsAdmin || amoraCanViewAnalytics || amoraCanReviewReports || amoraCanHandleSupport);
      return;
    }
    const page = control.dataset.page;
    const publicAction = ["home", "login", "signup"].includes(page);
    control.hidden = !amoraAuthenticated && !publicAction;
  });
}

async function refreshAmoraAdminAccess(user) {
  amoraIsAdmin = false;
  amoraCanViewAnalytics = false;
  amoraCanReviewReports = false;
  amoraCanHandleSupport = false;
  if (!user || !supabase) {
    updateAmoraAccess(user || null);
    return false;
  }
  try {
    const [owner, analytics, reports, support] = await Promise.all([
      supabase.rpc("is_amora_admin"),
      supabase.rpc("is_amora_staff", { p_permission: "analytics" }),
      supabase.rpc("is_amora_staff", { p_permission: "reports" }),
      supabase.rpc("is_amora_staff", { p_permission: "support" })
    ]);
    if (owner.error) throw owner.error;
    if (analytics.error) throw analytics.error;
    if (reports.error) throw reports.error;
    if (support.error) throw support.error;
    amoraIsAdmin = owner.data === true;
    amoraCanViewAnalytics = analytics.data === true || amoraIsAdmin;
    amoraCanReviewReports = reports.data === true || amoraIsAdmin;
    amoraCanHandleSupport = support.data === true || amoraIsAdmin;
  } catch (error) {
    console.warn("Amora staff access check failed:", error.message);
    amoraIsAdmin = false;
    amoraCanViewAnalytics = false;
    amoraCanReviewReports = false;
    amoraCanHandleSupport = false;
  }
  updateAmoraAccess(user);
  return amoraIsAdmin || amoraCanViewAnalytics || amoraCanReviewReports || amoraCanHandleSupport;
}

function showToast(message) {
  if (!toast) return;
  toast.textContent = message;
  toast.classList.add("show");
  window.clearTimeout(showToast.timer);
  showToast.timer = window.setTimeout(() => toast.classList.remove("show"), 4200);
}

function navigate(pageId) {
  if (pageId === "admin" && (!amoraAuthenticated || !(amoraIsAdmin || amoraCanViewAnalytics || amoraCanReviewReports || amoraCanHandleSupport))) {
    pageId = amoraAuthenticated ? "discover" : "home";
    showToast("Amora staff access is required.");
  }
  if (!amoraAuthenticated && !["home", "login", "signup", "terms"].includes(pageId)) {
    pageId = "home";
    showToast("Please log in to access Amora features.");
  }
  if (amoraAuthenticated && ["home", "login", "signup"].includes(pageId)) pageId = "discover";
  let target = document.getElementById(pageId);
  if (!target) {
    // A saved route from an older build (for example the retired member dashboard)
    // must not leave the app with every page hidden after an update.
    pageId = amoraAuthenticated ? "discover" : "home";
    target = document.getElementById(pageId);
    if (!target) return;
  }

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
  if (pageId === "admin") loadAdminDashboard();
  if (pageId === "group-dates") loadGroupDates();
  if (pageId === "communities") loadCommunities();
  if (pageId === "events") loadEvents();
  if (pageId === "music") loadMusicShares();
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



menuToggle?.addEventListener("click", () => {
  const open = nav.classList.toggle("open");
  menuToggle.setAttribute("aria-expanded", String(open));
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

// MEMBERSHIP PAYMENT CHECKOUT
async function beginMembershipCheckout(plan) {
  if (window.location.hostname !== "amoraconnect.vercel.app") {
    showToast("Payments are disabled on preview deployments.");
    return;
  }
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
    const { data: paymentStatusRows, error } = await supabase.rpc(
      "get_amora_membership_payment_status",
      { p_reference: reference }
    );
    if (error) throw error;
    const data = Array.isArray(paymentStatusRows) ? paymentStatusRows[0] : paymentStatusRows;

    if (data?.status === "successful") {
      const planName =
        data.plan.charAt(0).toUpperCase() + data.plan.slice(1);

      showToast(`${planName} membership payment confirmed!`);

      const cleanUrl = new URL(window.location.href);

      cleanUrl.searchParams.delete("payment");
      cleanUrl.searchParams.delete("reference");
      cleanUrl.searchParams.delete("trxref");

      window.history.replaceState({}, "", cleanUrl);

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
    const { data, error } = await supabase
      .from("profiles")
      .select("id, username, display_name, bio, avatar_url, country")
      .eq("is_discoverable", true)
      .in("visibility", ["public", "members"])
      .neq("id", user.id)
      .order("created_at", { ascending: false })
      .limit(30);

    if (error) throw error;

    if (!data || data.length === 0) {
      status.textContent = "No other members yet. Invite someone to join Amora!";
      return;
    }


const [likesResult, passesResult, blocksResult] = await Promise.all([
  supabase
    .from("profile_likes")
    .select("to_user_id")
    .eq("from_user_id", user.id),

  supabase
    .from("profile_passes")
    .select("to_user_id")
    .eq("from_user_id", user.id),

  supabase
    .from("user_blocks")
    .select("blocked_user_id")
    .eq("blocker_id", user.id)
]);

if (likesResult.error) throw likesResult.error;
if (passesResult.error) throw passesResult.error;
if (blocksResult.error) throw blocksResult.error;

const alreadySeen = new Set([
  ...(likesResult.data || []).map(item => item.to_user_id),
  ...(passesResult.data || []).map(item => item.to_user_id),
  ...(blocksResult.data || []).map(item => item.blocked_user_id)
]);


    const profiles = data.filter(
      profile => !alreadySeen.has(profile.id)
    );

    if (profiles.length === 0) {
      status.textContent = "You're all caught up! Check back for new members.";
      return;
    }

    const memberIds = profiles.map(profile => profile.id);

    // The selection table is owner-readable only. Use the safe RPC so Discover
    // displays a skin only while its membership or one-time purchase is valid.
    const { data: skinSelections, error: skinError } = await supabase.rpc(
      "get_amora_visible_profile_skins",
      { p_user_ids: memberIds }
    );

    if (skinError) console.warn("Discover skin lookup:", skinError);

    const skinMap = new Map(
      (skinSelections || []).map(item => [item.user_id, item.skin_id])
    );

    status.textContent = "Discover members and find your connection.";

    profiles.forEach((profile, profileIndex) => {
      const card = document.createElement("article");
      card.className = profileIndex === 0 ? "profile-card discover-featured-card" : "profile-card discover-mini-card";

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

      passButton.addEventListener("click", async () => {
        passButton.disabled = true;
        likeButton.disabled = true;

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
        }
      });

      likeButton.addEventListener("click", async () => {
        passButton.disabled = true;
        likeButton.disabled = true;

        try {
          const { error } = await supabase
            .rpc("send_amora_like", {
              p_to_user_id: profile.id
            });

          if (error) throw error;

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

actions.append(passButton, likeButton, blockButton, reportButton);

      card.append(actions);
      grid.append(card);
    });

  } catch (error) {
    console.error("Discover error:", error);
    status.textContent = "Unable to load members. Please refresh.";
    showToast(error.message || "Discover could not load.");
  }
}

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
discoverApplyFilters?.addEventListener("click", () => {
  const location = (discoverLocation?.value || "").toLowerCase();
  const onlineOnly = !!discoverOnlineOnly?.checked;
  const cards = [...(document.getElementById("profileGrid")?.children || [])];
  let shown = 0;
  cards.forEach(card => {
    const text = card.textContent.toLowerCase();
    const locationMatch = !location || text.includes(location);
    const onlineMatch = !onlineOnly || text.includes("online");
    card.hidden = !(locationMatch && onlineMatch);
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

// AMORA PROFILE SKIN SELECTION
async function loadProfileSkins(user) {
  if (!supabase) return;
  let currentPlan = "free";
  let selectedSkin = "classic-crown";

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
      "celestial": "premium", "obsidian-diamond": "premium"
    };
    if ((planRanks[currentPlan] || 1) < (planRanks[skinRequiredPlan[selectedSkin] || "free"] || 1)) {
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
    "celestial": "premium", "obsidian-diamond": "premium"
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
    const requiredPlan = skinRequiredPlan[skinId] || "premium";
    const allowed = (planRanks[currentPlan] || 1) >= (planRanks[requiredPlan] || 4);
    button.disabled = false;
    button.textContent = selectedSkin === skinId ? "Applied" :
      !user ? "Log in to continue" :
      allowed ? "Use this skin" : "Included with Premium";

    button.onclick = async () => {
      if (!user) {
        showToast("Please log in to continue.");
        navigate("login");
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

    await loadMyProfileMedia(user);

  } catch (error) {
    console.error("Profile loading error:", error);
    showToast("Could not load your profile.");
  }
}

// AMORA MEMBER MEMBERSHIP BADGE
async function loadMyProfileMedia(user) {
  const galleryGrid = document.getElementById("profileGalleryGrid");
  const voicePreview = document.getElementById("profileVoicePreview");
  if (!user || !supabase) return;
  galleryGrid?.replaceChildren();
  if (voicePreview) {
    voicePreview.removeAttribute("src");
    voicePreview.hidden = true;
  }

  try {
    const { data: photos, error } = await supabase
      .from("member_profile_gallery")
      .select("id, storage_path, caption, position")
      .eq("user_id", user.id)
      .order("position", { ascending: true })
      .order("created_at", { ascending: true });

    if (error) throw error;
    if (galleryGrid) {
      galleryGrid.replaceChildren();
      if (!photos?.length) {
        const empty = document.createElement("p");
        empty.className = "profile-media-empty";
        empty.textContent = "Your extra photos will appear here.";
        galleryGrid.append(empty);
      } else {
        for (const photo of photos) {
          const card = document.createElement("div");
          card.className = "profile-gallery-item";
          const image = document.createElement("img");
          image.alt = photo.caption || "Profile gallery photo";
          image.loading = "lazy";
          const { data: signedPhoto, error: signedPhotoError } = await supabase.storage
            .from("profile-media")
            .createSignedUrl(photo.storage_path, 3600);
          if (!signedPhotoError && signedPhoto?.signedUrl) image.src = signedPhoto.signedUrl;
          else image.alt = "Profile photo unavailable";
          const remove = document.createElement("button");
          remove.type = "button";
          remove.className = "profile-gallery-remove";
          remove.textContent = "Remove";
          remove.setAttribute("aria-label", "Remove profile gallery photo");
          remove.addEventListener("click", async () => {
            remove.disabled = true;
            try {
              const { error: rowError } = await supabase
                .from("member_profile_gallery")
                .delete()
                .eq("id", photo.id)
                .eq("user_id", user.id);
              if (rowError) throw rowError;
              const { error: storageError } = await supabase.storage
                .from("profile-media")
                .remove([photo.storage_path]);
              if (storageError) console.warn("Gallery object cleanup failed:", storageError.message);
              await loadMyProfileMedia(user);
            } catch (removeError) {
              remove.disabled = false;
              showToast(removeError.message || "Could not remove this photo.");
            }
          });
          card.append(image, remove);
          galleryGrid.append(card);
        }
      }
    }

    const { data: details, error: detailsError } = await supabase
      .from("member_profile_public_details")
      .select("voice_intro_path")
      .eq("user_id", user.id)
      .maybeSingle();
    if (detailsError) throw detailsError;
    if (voicePreview) {
      if (details?.voice_intro_path) {
        const { data: signedVoice, error: signedVoiceError } = await supabase.storage
          .from("profile-media")
          .createSignedUrl(details.voice_intro_path, 3600);
        if (signedVoiceError || !signedVoice?.signedUrl) throw signedVoiceError || new Error("Voice introduction unavailable.");
        voicePreview.src = signedVoice.signedUrl;
        voicePreview.hidden = false;
      } else {
        voicePreview.removeAttribute("src");
        voicePreview.hidden = true;
      }
    }
  } catch (error) {
    console.warn("Profile media is not available yet:", error.message);
    if (galleryGrid && !galleryGrid.childElementCount) {
      const empty = document.createElement("p");
      empty.className = "profile-media-empty";
      empty.textContent = "Profile media will appear here when enabled.";
      galleryGrid.append(empty);
    }
  }
}

async function loadAdminAnalytics() {
  const box = document.getElementById("adminAnalyticsContent");
  const range = document.getElementById("adminAnalyticsRange");
  if (!box || !supabase || !(amoraIsAdmin || amoraCanViewAnalytics)) return;
  box.textContent = "Loading performance…";
  const days = Number(range?.value || 30);
  const { data, error } = await supabase.rpc("admin_get_amora_analytics", { p_days: days });
  if (error) {
    box.textContent = "Analytics are not available yet. The analytics database draft must be validated and enabled first.";
    console.error("Amora analytics error:", error);
    return;
  }
  const metrics = [
    ["Registered members", data.total_members],
    ["New members in period", data.new_members],
    ["Online in last 5 minutes", data.online_5m],
    ["Active in last 24 hours", data.active_24h],
    ["Active in last 7 days", data.active_7d],
    ["Active in last 30 days", data.active_30d],
    ["Matches created", data.matches_created],
    ["Likes sent", data.likes_sent],
    ["Messages sent", data.messages_sent],
    ["Current paid members", data.paid_members],
    ["Successful payments", data.successful_payments],
    ["Membership revenue", `KSh ${Number(data.revenue_kes || 0).toLocaleString("en-KE")}`]
  ];
  box.replaceChildren();
  const cards = document.createElement("div");
  cards.className = "admin-analytics-cards";
  for (const [label, value] of metrics) {
    const card = document.createElement("article");
    card.className = "admin-analytics-card";
    const strong = document.createElement("strong");
    strong.textContent = typeof value === "number" ? value.toLocaleString("en-KE") : String(value ?? "0");
    const small = document.createElement("span");
    small.textContent = label;
    card.append(strong, small);
    cards.append(card);
  }
  const tiers = document.createElement("div");
  tiers.className = "admin-analytics-tiers";
  const title = document.createElement("h3");
  title.textContent = "Active membership breakdown";
  tiers.append(title);
  const names = [["free","Free"],["plus","Plus"],["vip","VIP"],["premium","Premium"]];
  for (const [key,label] of names) {
    const row = document.createElement("div");
    row.className = "admin-analytics-tier-row";
    const name = document.createElement("span");
    name.textContent = label;
    const count = document.createElement("strong");
    count.textContent = Number(data.membership_tiers?.[key] || 0).toLocaleString("en-KE");
    row.append(name,count);
    tiers.append(row);
  }
  const note = document.createElement("p");
  note.className = "admin-analytics-note";
  note.textContent = "Active users are measured from Amora activity heartbeats. Online means seen within the last 5 minutes; backgrounded or offline devices may take time to expire.";
  box.append(cards,tiers,note);
}

async function loadAdminStaff() {
  const panel = document.getElementById("adminStaffPanel");
  const list = document.getElementById("adminStaffList");
  const form = document.getElementById("adminStaffForm");
  if (!panel || !list || !form) return;
  panel.hidden = !amoraIsAdmin;
  if (!amoraIsAdmin) return;

  list.textContent = "Loading staff…";
  const { data, error } = await supabase.rpc("admin_list_amora_staff");
  if (error) {
    list.textContent = "Could not load staff accounts.";
    console.error("Admin staff list error:", error);
    return;
  }
  list.replaceChildren();
  const staff = data || [];
  if (!staff.length) {
    list.textContent = "No staff members have been added.";
  }
  for (const member of staff) {
    const row = document.createElement("article");
    row.className = "admin-staff-row";
    const identity = document.createElement("div");
    identity.className = "admin-staff-identity";
    const id = document.createElement("strong");
    id.textContent = member.user_id;
    const meta = document.createElement("small");
    meta.textContent = `${member.staff_role} · Added ${member.created_at ? new Date(member.created_at).toLocaleDateString() : "date unavailable"}`;
    identity.append(id, meta);
    const controls = document.createElement("div");
    controls.className = "admin-staff-controls";
    const role = document.createElement("select");
    role.setAttribute("aria-label", "Staff role");
    for (const value of ["analyst", "moderator", "support"]) {
      const option = document.createElement("option");
      option.value = value;
      option.textContent = value[0].toUpperCase() + value.slice(1);
      role.append(option);
    }
    role.value = member.staff_role;
    const save = document.createElement("button");
    save.type = "button";
    save.className = "btn secondary";
    save.textContent = "Save role";
    save.addEventListener("click", async () => {
      save.disabled = true;
      try {
        const { error: updateError } = await supabase.rpc("admin_set_amora_staff", {
          p_user_id: member.user_id,
          p_role: role.value
        });
        if (updateError) throw updateError;
        showToast("Staff role updated.");
        await loadAdminStaff();
      } catch (err) {
        save.disabled = false;
        showToast(err.message || "Could not update staff role.");
      }
    });
    const revoke = document.createElement("button");
    revoke.type = "button";
    revoke.className = "btn secondary";
    revoke.textContent = "Revoke";
    revoke.addEventListener("click", async () => {
      if (!window.confirm("Remove this person's Amora staff access?")) return;
      revoke.disabled = true;
      try {
        const { error: revokeError } = await supabase.rpc("admin_revoke_amora_staff", {
          p_user_id: member.user_id
        });
        if (revokeError) throw revokeError;
        showToast("Staff access revoked.");
        await loadAdminStaff();
      } catch (err) {
        revoke.disabled = false;
        showToast(err.message || "Could not revoke staff access.");
      }
    });
    controls.append(role, save, revoke);
    row.append(identity, controls);
    list.append(row);
  }
  if (!form.dataset.bound) {
    form.dataset.bound = "true";
    form.addEventListener("submit", async event => {
      event.preventDefault();
      const userId = form.elements.user_id.value.trim();
      const staffRole = form.elements.staff_role.value;
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
        showToast("Enter a valid member account UUID.");
        return;
      }
      const submit = form.querySelector('button[type="submit"]');
      submit.disabled = true;
      try {
        const { error: grantError } = await supabase.rpc("admin_set_amora_staff", {
          p_user_id: userId,
          p_role: staffRole
        });
        if (grantError) throw grantError;
        form.reset();
        showToast("Staff access saved.");
        await loadAdminStaff();
      } catch (err) {
        showToast(err.message || "Could not save staff access.");
      } finally {
        submit.disabled = false;
      }
    });
  }
}

async function loadAdminSupportTickets() {
  const list = document.getElementById('adminSupportList');
  const filter = document.getElementById('adminSupportStatus');
  if (!list || !filter || !supabase || !(amoraIsAdmin || amoraCanHandleSupport)) return;
  list.textContent = 'Loading support requests…';
  const result = await supabase.rpc('admin_list_support_tickets', { p_status: filter.value });
  if (result.error) { list.textContent = 'Could not load support requests.'; console.error('Amora support inbox error:', result.error); return; }
  list.replaceChildren();
  const tickets = result.data || [];
  if (!tickets.length) { list.textContent = 'No support requests in this view.'; return; }
  for (const ticket of tickets) {
    const card = document.createElement('article'); card.className = 'admin-support-ticket';
    const heading = document.createElement('h3'); heading.textContent = ticket.subject;
    const member = document.createElement('small'); member.textContent = (ticket.member_display_name || ticket.member_username || 'Amora member') + ' · ' + ticket.category + ' · ' + ticket.ticket_status;
    const message = document.createElement('p'); message.textContent = ticket.message;
    const reply = document.createElement('textarea'); reply.rows = 3; reply.maxLength = 3000; reply.placeholder = 'Write a private reply…'; reply.value = ticket.staff_reply || '';
    const status = document.createElement('select'); status.setAttribute('aria-label','Support ticket status');
    for (const value of ['open','in_progress','resolved','closed']) { const option = document.createElement('option'); option.value = value; option.textContent = value.replace('_',' '); status.append(option); }
    status.value = ticket.ticket_status;
    const save = document.createElement('button'); save.type = 'button'; save.className = 'btn primary'; save.textContent = 'Save reply';
    save.addEventListener('click', async () => {
      if (reply.value.trim().length < 2) { showToast('Write a reply of at least 2 characters.'); return; }
      save.disabled = true;
      try { const saved = await supabase.rpc('admin_reply_support_ticket', { p_ticket_id: ticket.ticket_id, p_reply: reply.value.trim(), p_status: status.value }); if (saved.error) throw saved.error; showToast('Support reply saved.'); await loadAdminSupportTickets(); }
      catch (err) { showToast(err.message || 'Could not save support reply.'); } finally { save.disabled = false; }
    });
    card.append(heading,member,message,reply,status,save); list.append(card);
  }
}
async function loadEvents() {
  const list = document.getElementById("eventList");
  if (!list || !supabase || !amoraAuthenticated) return;
  const { data: userData, error: userError } = await supabase.auth.getUser();
  if (userError || !userData.user) {
    list.textContent = "Sign in to discover events.";
    return;
  }
  const user = userData.user;
  list.textContent = "Loading upcoming events…";
  try {
    const [eventResult, rsvpResult] = await Promise.all([
      supabase.from("amora_events")
        .select("id,host_user_id,title,category,venue,starts_at,description,capacity,status")
        .eq("status","planned")
        .order("starts_at",{ascending:true}),
      supabase.from("amora_event_rsvps")
        .select("event_id,status")
        .eq("user_id",user.id)
    ]);
    if (eventResult.error) throw eventResult.error;
    if (rsvpResult.error) throw rsvpResult.error;
    const events = eventResult.data || [];
    const myRsvps = new Map((rsvpResult.data || []).map(row => [row.event_id,row.status]));
    const ids = events.map(item => item.id);
    let counts = new Map();
    if (ids.length) {
      const { data, error } = await supabase.rpc("get_amora_event_rsvp_counts",{p_event_ids:ids});
      if (error) throw error;
      counts = new Map((data || []).map(row => [row.event_id,Number(row.going_count)]));
    }
    list.replaceChildren();
    if (!events.length) {
      list.textContent = "No upcoming events are available right now.";
      return;
    }
    for (const item of events) {
      const card = document.createElement("article");
      card.className = "event-card";
      const heading = document.createElement("h3");
      heading.textContent = item.title;
      const meta = document.createElement("small");
      const going = counts.get(item.id) || 0;
      meta.textContent = `${item.category} · ${item.venue} · ${new Date(item.starts_at).toLocaleString()} · ${item.capacity ? `${going}/${item.capacity} going` : `${going} going`}`;
      const description = document.createElement("p");
      description.textContent = item.description;
      card.append(heading,meta,description);
      if (item.host_user_id !== user.id) {
        card.append(createAmoraContentReportButton("event",item.id,"Events"));
      }

      const isHost = item.host_user_id === user.id;
      const isGoing = myRsvps.get(item.id) === "going";
      if (isHost) {
        const cancel = document.createElement("button");
        cancel.type = "button";
        cancel.className = "btn secondary";
        cancel.textContent = "Cancel event";
        cancel.addEventListener("click",async()=>{
          cancel.disabled=true;
          try {
            const {error}=await supabase.rpc("cancel_amora_event",{p_event_id:item.id});
            if(error) throw error;
            showToast("Event cancelled.");
            await loadEvents();
          } catch(error) {
            showToast(error.message || "Could not cancel event.");
            cancel.disabled=false;
          }
        });
        card.append(cancel);
      } else if (isGoing) {
        const leave = document.createElement("button");
        leave.type = "button";
        leave.className = "btn secondary";
        leave.textContent = "Leave event";
        leave.addEventListener("click",async()=>{
          leave.disabled=true;
          try {
            const {error}=await supabase.rpc("leave_amora_event",{p_event_id:item.id});
            if(error) throw error;
            showToast("You left the event.");
            await loadEvents();
          } catch(error) {
            showToast(error.message || "Could not leave event.");
            leave.disabled=false;
          }
        });
        card.append(leave);
      } else {
        const rsvp = document.createElement("button");
        rsvp.type = "button";
        rsvp.className = "btn primary";
        rsvp.textContent = "RSVP — I'm going";
        rsvp.addEventListener("click",async()=>{
          rsvp.disabled=true;
          try {
            const {error}=await supabase.rpc("rsvp_amora_event",{p_event_id:item.id});
            if(error) throw error;
            showToast("Your RSVP is confirmed.");
            await loadEvents();
          } catch(error) {
            showToast(error.message || "Could not RSVP.");
            rsvp.disabled=false;
          }
        });
        card.append(rsvp);
      }
      list.append(card);
    }
  } catch(error) {
    list.textContent = "Events could not be loaded. The feature may not be enabled yet.";
    console.error("Events load error:",error);
  }
}

const eventCreateForm = document.getElementById("eventCreateForm");
if (eventCreateForm) {
  const startsAt = document.getElementById("eventStartsAt");
  if (startsAt) {
    const localNow = new Date(Date.now()-new Date().getTimezoneOffset()*60000);
    startsAt.min = localNow.toISOString().slice(0,16);
  }
  eventCreateForm.addEventListener("submit",async event=>{
    event.preventDefault();
    const status=document.getElementById("eventCreateStatus");
    const submit=eventCreateForm.querySelector('button[type="submit"]');
    const formData=new FormData(eventCreateForm);
    const startsValue=String(formData.get("starts_at")||"");
    const capacityValue=String(formData.get("capacity")||"").trim();
    const capacity=capacityValue ? Number(capacityValue) : null;
    if(!startsValue || Number.isNaN(new Date(startsValue).getTime()) || (capacity!==null && (!Number.isInteger(capacity)||capacity<2||capacity>200))) {
      if(status) status.textContent="Check the event date and optional capacity.";
      return;
    }
    submit.disabled=true;
    if(status) status.textContent="Creating your event…";
    try {
      const {error}=await supabase.rpc("create_amora_event",{
        p_title:String(formData.get("title")||"").trim(),
        p_category:String(formData.get("category")||""),
        p_venue:String(formData.get("venue")||"").trim(),
        p_starts_at:new Date(startsValue).toISOString(),
        p_description:String(formData.get("description")||"").trim(),
        p_capacity:capacity
      });
      if(error) throw error;
      eventCreateForm.reset();
      if(startsAt) {
        const localNow=new Date(Date.now()-new Date().getTimezoneOffset()*60000);
        startsAt.min=localNow.toISOString().slice(0,16);
      }
      if(status) status.textContent="Your event is now listed.";
      showToast("Event created.");
      await loadEvents();
    } catch(error) {
      if(status) status.textContent="We could not create your event.";
      showToast(error.message || "Could not create event.");
    } finally {
      submit.disabled=false;
    }
  });
}

async function loadMusicShares() {
  const list=document.getElementById("musicFeed");
  if(!list || !supabase || !amoraAuthenticated) return;
  const {data:userData,error:userError}=await supabase.auth.getUser();
  if(userError || !userData.user) {
    list.textContent="Sign in to discover music shares.";
    return;
  }
  const user=userData.user;
  list.textContent="Loading music shares…";
  try {
    const {data:shares,error}=await supabase.from("amora_music_shares")
      .select("id,user_id,title,artist,music_url,note,created_at")
      .order("created_at",{ascending:false})
      .limit(50);
    if(error) throw error;
    list.replaceChildren();
    if(!shares?.length) {
      list.textContent="No music shares yet. Share a song to start the feed.";
      return;
    }
    const authorIds=[...new Set(shares.map(share=>share.user_id))];
    const {data:authors,error:authorsError}=await supabase.from("profiles")
      .select("id,username,display_name")
      .in("id",authorIds);
    if(authorsError) throw authorsError;
    const authorMap=new Map((authors||[]).map(author=>[author.id,author]));
    for(const share of shares) {
      const card=document.createElement("article");
      card.className="music-share-card";
      const title=document.createElement("h3");
      title.textContent=share.title;
      const author=authorMap.get(share.user_id);
      const meta=document.createElement("small");
      meta.textContent=`${share.artist} · ${author?.display_name || author?.username || "Amora member"} · ${new Date(share.created_at).toLocaleDateString()}`;
      const note=document.createElement("p");
      note.textContent=share.note || "Shared with the Amora community.";
      card.append(title,meta,note);
      if(share.music_url && share.music_url.startsWith("https://")) {
        const link=document.createElement("a");
        link.href=share.music_url;
        link.target="_blank";
        link.rel="noopener noreferrer";
        link.textContent="Open music link";
        card.append(link);
      }
      if(share.user_id!==user.id) {
        card.append(createAmoraContentReportButton("music_share",share.id,"Music Discovery"));
      }
      if(share.user_id===user.id) {
        const remove=document.createElement("button");
        remove.type="button";
        remove.className="btn secondary";
        remove.textContent="Delete share";
        remove.addEventListener("click",async()=>{
          remove.disabled=true;
          try {
            const {error}=await supabase.rpc("delete_amora_music_share",{p_share_id:share.id});
            if(error) throw error;
            showToast("Music share deleted.");
            await loadMusicShares();
          } catch(error) {
            showToast(error.message || "Could not delete music share.");
            remove.disabled=false;
          }
        });
        card.append(remove);
      }
      list.append(card);
    }
  } catch(error) {
    list.textContent="Music Discovery could not be loaded. The feature may not be enabled yet.";
    console.error("Music shares load error:",error);
  }
}

const musicShareForm=document.getElementById("musicShareForm");
if(musicShareForm) {
  musicShareForm.addEventListener("submit",async event=>{
    event.preventDefault();
    const status=document.getElementById("musicShareStatus");
    const submit=musicShareForm.querySelector('button[type="submit"]');
    const formData=new FormData(musicShareForm);
    const musicUrl=String(formData.get("music_url")||"").trim();
    if(musicUrl) {
      let parsedUrl;
      try { parsedUrl = new URL(musicUrl); } catch { parsedUrl = null; }
      const trustedHosts = ["open.spotify.com","spotify.com","youtube.com","youtu.be","music.apple.com","soundcloud.com","deezer.com","tidal.com"];
      const trustedHost = parsedUrl && trustedHosts.some(host => parsedUrl.hostname === host || parsedUrl.hostname.endsWith(`.${host}`));
      if(!parsedUrl || parsedUrl.protocol !== "https:" || !trustedHost) {
        if(status) status.textContent="Use an HTTPS link from Spotify, YouTube, Apple Music, SoundCloud, Deezer or Tidal.";
        return;
      }
    }
    submit.disabled=true;
    if(status) status.textContent="Sharing your song…";
    try {
      const {error}=await supabase.rpc("create_amora_music_share",{
        p_title:String(formData.get("title")||"").trim(),
        p_artist:String(formData.get("artist")||"").trim(),
        p_music_url:musicUrl || null,
        p_note:String(formData.get("note")||"").trim() || null
      });
      if(error) throw error;
      musicShareForm.reset();
      if(status) status.textContent="Your music share is live.";
      showToast("Music shared.");
      await loadMusicShares();
    } catch(error) {
      if(status) status.textContent="We could not share your song.";
      showToast(error.message || "Could not share music.");
    } finally {
      submit.disabled=false;
    }
  });
}

async function loadCommunities() {
  const list = document.getElementById("communityList");
  if (!list || !supabase || !amoraAuthenticated) return;
  const { data: userData, error: userError } = await supabase.auth.getUser();
  if (userError || !userData.user) {
    list.textContent = "Sign in to explore communities.";
    return;
  }
  const user = userData.user;
  list.textContent = "Loading communities…";
  try {
    const [communityResult, membershipResult] = await Promise.all([
      supabase.from("amora_communities")
        .select("id,name,slug,topic,description,created_by,created_at")
        .eq("is_active", true)
        .order("created_at", { ascending: true }),
      supabase.from("amora_community_members")
        .select("community_id")
        .eq("user_id", user.id)
    ]);
    if (communityResult.error) throw communityResult.error;
    if (membershipResult.error) throw membershipResult.error;
    const communities = communityResult.data || [];
    const joined = new Set((membershipResult.data || []).map(row => row.community_id));
    const ids = communities.map(community => community.id);
    let counts = new Map();
    if (ids.length) {
      const { data, error } = await supabase.rpc("get_amora_community_member_counts", { p_community_ids: ids });
      if (error) throw error;
      counts = new Map((data || []).map(row => [row.community_id, Number(row.member_count)]));
    }
    list.replaceChildren();
    if (!communities.length) {
      list.textContent = "No communities are available right now.";
      return;
    }

    for (const community of communities) {
      const card = document.createElement("article");
      card.className = "community-card";
      const heading = document.createElement("h3");
      heading.textContent = community.name;
      const meta = document.createElement("small");
      meta.textContent = `${community.topic} · ${counts.get(community.id) || 0} members`;
      const description = document.createElement("p");
      description.textContent = community.description;
      card.append(heading, meta, description);

      const membership = joined.has(community.id);
      const action = document.createElement("button");
      action.type = "button";
      action.className = membership ? "btn secondary" : "btn primary";
      action.textContent = membership ? "Leave community" : "Join community";
      action.addEventListener("click", async () => {
        action.disabled = true;
        try {
          const { error } = await supabase.rpc(
            membership ? "leave_amora_community" : "join_amora_community",
            { p_community_id: community.id }
          );
          if (error) throw error;
          showToast(membership ? "You left the community." : "You joined the community.");
          await loadCommunities();
        } catch (error) {
          showToast(error.message || "Could not update community membership.");
          action.disabled = false;
        }
      });
      card.append(action);

      if (membership) {
        const feed = document.createElement("div");
        feed.className = "community-post-feed";
        const postForm = document.createElement("form");
        postForm.className = "community-post-form";
        const postInput = document.createElement("textarea");
        postInput.rows = 2;
        postInput.maxLength = 1000;
        postInput.required = true;
        postInput.placeholder = "Share something with this community…";
        const postButton = document.createElement("button");
        postButton.type = "submit";
        postButton.className = "btn secondary";
        postButton.textContent = "Share post";
        postForm.append(postInput, postButton);
        postForm.addEventListener("submit", async event => {
          event.preventDefault();
          const body = postInput.value.trim();
          if (!body || body.length > 1000) return;
          postButton.disabled = true;
          try {
            const { error } = await supabase.rpc("create_amora_community_post", {
              p_community_id: community.id,
              p_body: body
            });
            if (error) throw error;
            showToast("Your community post was shared.");
            await loadCommunities();
          } catch (error) {
            showToast(error.message || "Could not share your post.");
            postButton.disabled = false;
          }
        });
        feed.append(postForm);
        const { data: posts, error: postsError } = await supabase
          .from("amora_community_posts")
          .select("id,user_id,body,created_at")
          .eq("community_id", community.id)
          .order("created_at", { ascending: false })
          .limit(20);
        if (postsError) throw postsError;
        const authorIds = [...new Set((posts || []).map(post => post.user_id))];
        let authorMap = new Map();
        if (authorIds.length) {
          const { data: authors, error: authorsError } = await supabase
            .from("profiles")
            .select("id,username,display_name")
            .in("id", authorIds);
          if (authorsError) throw authorsError;
          authorMap = new Map((authors || []).map(author => [author.id, author]));
        }
        if (!posts?.length) {
          const empty = document.createElement("p");
          empty.className = "community-empty-feed";
          empty.textContent = "Be the first to share something here.";
          feed.append(empty);
        } else {
          for (const post of posts) {
            const item = document.createElement("article");
            item.className = "community-post";
            const author = authorMap.get(post.user_id);
            const authorName = document.createElement("strong");
            authorName.textContent = author?.display_name || author?.username || "Amora member";
            const date = document.createElement("small");
            date.textContent = new Date(post.created_at).toLocaleString();
            const body = document.createElement("p");
            body.textContent = post.body;
            item.append(authorName,date,body);
            if (post.user_id !== user.id) {
              item.append(createAmoraContentReportButton("community_post",post.id,"Communities"));
            }
            feed.append(item);
          }
        }
        card.append(feed);
      }
      list.append(card);
    }
  } catch (error) {
    list.textContent = "Communities could not be loaded. The feature may not be enabled yet.";
    console.error("Communities load error:", error);
  }
}

const communityCreateForm = document.getElementById("communityCreateForm");
if (communityCreateForm) {
  communityCreateForm.addEventListener("submit", async event => {
    event.preventDefault();
    const status = document.getElementById("communityCreateStatus");
    const submit = communityCreateForm.querySelector('button[type="submit"]');
    const formData = new FormData(communityCreateForm);
    const name = String(formData.get("name") || "").trim();
    const topic = String(formData.get("topic") || "");
    const description = String(formData.get("description") || "").trim();
    if (name.length < 3 || name.length > 60 || description.length < 10 || description.length > 300) {
      if (status) status.textContent = "Check the community name and description lengths.";
      return;
    }
    submit.disabled = true;
    if (status) status.textContent = "Creating your community…";
    try {
      const { error } = await supabase.rpc("create_amora_community", {
        p_name: name,
        p_topic: topic,
        p_description: description
      });
      if (error) throw error;
      communityCreateForm.reset();
      if (status) status.textContent = "Your community is ready.";
      showToast("Community created.");
      await loadCommunities();
    } catch (error) {
      if (status) status.textContent = "We could not create the community.";
      showToast(error.message || "Could not create community.");
    } finally {
      submit.disabled = false;
    }
  });
}

async function loadGroupDateMatches(user) {
  const box = document.getElementById("groupDateInvitees");
  if (!box || !supabase || !user) return;
  box.textContent = "Loading your available matches…";
  try {
    const { data: matches, error: matchesError } = await supabase
      .from("matches")
      .select("id,user_a,user_b")
      .or(`user_a.eq.${user.id},user_b.eq.${user.id}`);
    if (matchesError) throw matchesError;

    const peers = [];
    for (const match of matches || []) {
      const peerId = match.user_a === user.id ? match.user_b : match.user_a;
      const { data: blocked, error: blockError } = await supabase.rpc("are_users_blocked", {
        user_one: user.id,
        user_two: peerId
      });
      if (blockError) throw blockError;
      if (!blocked) peers.push(peerId);
    }

    box.replaceChildren();
    if (!peers.length) {
      box.textContent = "You need an available match before you can create a group date.";
      return;
    }
    const { data: profiles, error: profilesError } = await supabase
      .from("profiles")
      .select("id,username,display_name")
      .in("id", peers);
    if (profilesError) throw profilesError;
    const profileMap = new Map((profiles || []).map(profile => [profile.id, profile]));
    for (const peerId of peers) {
      const profile = profileMap.get(peerId);
      if (!profile) continue;
      const label = document.createElement("label");
      label.className = "group-date-invitee";
      const input = document.createElement("input");
      input.type = "checkbox";
      input.name = "group_date_invitee";
      input.value = peerId;
      input.addEventListener("change", () => {
        const selected = box.querySelectorAll('input[name="group_date_invitee"]:checked');
        if (selected.length > 5) {
          input.checked = false;
          showToast("You can invite up to five matches.");
        }
      });
      const name = document.createElement("span");
      name.textContent = profile.display_name || profile.username || "Amora member";
      label.append(input, name);
      box.append(label);
    }
  } catch (error) {
    box.textContent = "Your matches could not be loaded right now.";
    console.error("Group Dates match list error:", error);
  }
}

async function submitAmoraContentReport(targetType,targetId,sourceLabel,button) {
  if (!supabase || !amoraAuthenticated || !targetId) return;
  if (!window.confirm("Send this content to Amora moderators for review?")) return;
  if (button) button.disabled = true;
  try {
    const { error } = await supabase.rpc("submit_amora_content_report", {
      p_target_type: targetType,
      p_target_id: targetId,
      p_reason: "inappropriate_content",
      p_details: `Reported from the ${sourceLabel} feature.`
    });
    if (error) throw error;
    showToast("Report sent privately to Amora moderators.");
  } catch (error) {
    showToast(error.message || "Could not submit this content report.");
    if (button) button.disabled = false;
  }
}

function createAmoraContentReportButton(targetType,targetId,sourceLabel) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "btn secondary content-report-button";
  button.textContent = "Report";
  button.addEventListener("click",() => submitAmoraContentReport(targetType,targetId,sourceLabel,button));
  return button;
}

async function loadGroupDates() {
  const list = document.getElementById("groupDateList");
  const form = document.getElementById("groupDateForm");
  if (!list || !form || !supabase || !amoraAuthenticated) return;
  const { data: userData, error: userError } = await supabase.auth.getUser();
  if (userError || !userData.user) {
    list.textContent = "Sign in to view your group dates.";
    return;
  }
  const user = userData.user;
  await loadGroupDateMatches(user);
  list.textContent = "Loading your group dates…";
  try {
    const { data: memberships, error: membershipError } = await supabase
      .from("amora_group_date_members")
      .select("group_date_id,status")
      .eq("user_id", user.id);
    if (membershipError) throw membershipError;
    const membershipMap = new Map((memberships || []).map(item => [item.group_date_id, item.status]));
    const ids = [...membershipMap.keys()];
    if (!ids.length) {
      list.textContent = "No group dates yet. Invite a few matches to plan one together.";
      return;
    }
    const { data: dates, error: datesError } = await supabase
      .from("amora_group_dates")
      .select("id,host_user_id,title,venue,starts_at,description,status")
      .in("id", ids)
      .order("starts_at", { ascending: true });
    if (datesError) throw datesError;
    list.replaceChildren();
    if (!dates?.length) {
      list.textContent = "No available group dates. An invitation may have become unavailable.";
      return;
    }

    for (const date of dates) {
      const card = document.createElement("article");
      card.className = "group-date-card";
      const heading = document.createElement("h3");
      heading.textContent = date.title;
      const meta = document.createElement("small");
      meta.textContent = `${date.venue} · ${new Date(date.starts_at).toLocaleString()} · ${date.status}`;
      const description = document.createElement("p");
      description.textContent = date.description || "A group date with your matches.";
      const memberStatus = document.createElement("p");
      memberStatus.className = "group-date-member-status";
      memberStatus.textContent = membershipMap.get(date.id) === "invited"
        ? "Invitation waiting for your response"
        : date.host_user_id === user.id ? "You are hosting this group date" : "You are participating";
      card.append(heading, meta, description, memberStatus);
      if (date.host_user_id !== user.id) {
        card.append(createAmoraContentReportButton("group_date",date.id,"Group Dates"));
      }

      if (membershipMap.get(date.id) === "invited" && date.status === "planned") {
        for (const response of ["accepted", "declined"]) {
          const action = document.createElement("button");
          action.type = "button";
          action.className = response === "accepted" ? "btn primary" : "btn secondary";
          action.textContent = response === "accepted" ? "Accept invitation" : "Decline";
          action.addEventListener("click", async () => {
            action.disabled = true;
            try {
              const { error } = await supabase.rpc("respond_amora_group_date", {
                p_group_date_id: date.id,
                p_response: response
              });
              if (error) throw error;
              showToast(response === "accepted" ? "Group date accepted." : "Invitation declined.");
              await loadGroupDates();
            } catch (error) {
              showToast(error.message || "Could not update invitation.");
              action.disabled = false;
            }
          });
          card.append(action);
        }
      }

      if (date.host_user_id === user.id && date.status === "planned") {
        const cancel = document.createElement("button");
        cancel.type = "button";
        cancel.className = "btn secondary";
        cancel.textContent = "Cancel group date";
        cancel.addEventListener("click", async () => {
          cancel.disabled = true;
          try {
            const { error } = await supabase.rpc("cancel_amora_group_date", { p_group_date_id: date.id });
            if (error) throw error;
            showToast("Group date cancelled.");
            await loadGroupDates();
          } catch (error) {
            showToast(error.message || "Could not cancel this group date.");
            cancel.disabled = false;
          }
        });
        card.append(cancel);
      }

      const rosterButton = document.createElement("button");
      rosterButton.type = "button";
      rosterButton.className = "btn secondary";
      rosterButton.textContent = "View participants";
      rosterButton.addEventListener("click", async () => {
        rosterButton.disabled = true;
        try {
          const { data, error } = await supabase.rpc("get_amora_group_date_roster", { p_group_date_id: date.id });
          if (error) throw error;
          let roster = card.querySelector(".group-date-roster");
          if (!roster) {
            roster = document.createElement("p");
            roster.className = "group-date-roster";
            card.append(roster);
          }
          roster.textContent = (data || []).map(person => person.display_name || person.username || "Amora member").join(", ") || "No participants to show.";
        } catch (error) {
          showToast(error.message || "Could not load participants.");
        } finally {
          rosterButton.disabled = false;
        }
      });
      card.append(rosterButton);
      list.append(card);
    }
  } catch (error) {
    list.textContent = "Your group dates could not be loaded. The feature may not be enabled yet.";
    console.error("Group Dates load error:", error);
  }
}

const groupDateForm = document.getElementById("groupDateForm");
if (groupDateForm) {
  const startsAt = document.getElementById("groupDateStartsAt");
  if (startsAt) {
    const localNow = new Date(Date.now() - new Date().getTimezoneOffset() * 60000);
    startsAt.min = localNow.toISOString().slice(0, 16);
  }
  groupDateForm.addEventListener("submit", async event => {
    event.preventDefault();
    const status = document.getElementById("groupDateFormStatus");
    const submit = groupDateForm.querySelector('button[type="submit"]');
    if (!supabase || !amoraAuthenticated) {
      if (status) status.textContent = "Please sign in to plan a group date.";
      return;
    }
    const selected = [...groupDateForm.querySelectorAll('input[name="group_date_invitee"]:checked')].map(input => input.value);
    if (selected.length < 1 || selected.length > 5) {
      if (status) status.textContent = "Choose between one and five available matches.";
      return;
    }
    const formData = new FormData(groupDateForm);
    const startsValue = String(formData.get("starts_at") || "");
    if (!startsValue || Number.isNaN(new Date(startsValue).getTime())) {
      if (status) status.textContent = "Choose a valid date and time.";
      return;
    }
    submit.disabled = true;
    if (status) status.textContent = "Creating your group date…";
    try {
      const { error } = await supabase.rpc("create_amora_group_date", {
        p_title: String(formData.get("title") || "").trim(),
        p_venue: String(formData.get("venue") || "").trim(),
        p_starts_at: new Date(startsValue).toISOString(),
        p_description: String(formData.get("description") || "").trim(),
        p_invitee_ids: selected
      });
      if (error) throw error;
      groupDateForm.reset();
      if (startsAt) {
        const localNow = new Date(Date.now() - new Date().getTimezoneOffset() * 60000);
        startsAt.min = localNow.toISOString().slice(0, 16);
      }
      if (status) status.textContent = "Your group date invitations have been sent.";
      showToast("Group date created.");
      const { data: userData } = await supabase.auth.getUser();
      await loadGroupDates(userData?.user);
    } catch (error) {
      if (status) status.textContent = "We could not create that group date.";
      showToast(error.message || "Could not create group date.");
    } finally {
      submit.disabled = false;
    }
  });
}

async function loadMySupportTickets(user) {
  const list = document.getElementById("memberSupportTickets");
  if (!list) return;
  if (!user || !supabase) {
    list.textContent = "Sign in to view your support requests.";
    return;
  }
  list.textContent = "Loading your support requests…";
  const { data, error } = await supabase
    .from("amora_support_tickets")
    .select("id,category,subject,message,status,staff_reply,created_at")
    .eq("user_id", user.id)
    .order("created_at", { ascending: false })
    .limit(10);
  if (error) {
    list.textContent = "Your support history is temporarily unavailable.";
    console.error("Member support history error:", error);
    return;
  }
  list.replaceChildren();
  const tickets = data || [];
  if (!tickets.length) {
    list.textContent = "You have not sent a support request yet.";
    return;
  }
  for (const ticket of tickets) {
    const card = document.createElement("article");
    card.className = "amora-member-support-ticket";
    const heading = document.createElement("h4");
    heading.textContent = ticket.subject;
    const meta = document.createElement("small");
    meta.textContent = `${ticket.category.replace("_", " ")} · ${ticket.status.replace("_", " ")} · ${new Date(ticket.created_at).toLocaleDateString()}`;
    const message = document.createElement("p");
    message.textContent = ticket.message;
    card.append(heading, meta, message);
    if (ticket.staff_reply) {
      const reply = document.createElement("p");
      const label = document.createElement("strong");
      label.textContent = "Amora support: ";
      reply.append(label, document.createTextNode(ticket.staff_reply));
      card.append(reply);
    }
    list.append(card);
  }
}

const memberSupportForm = document.getElementById("memberSupportForm");
if (memberSupportForm) {
  memberSupportForm.addEventListener("submit", async event => {
    event.preventDefault();
    const status = document.getElementById("memberSupportStatus");
    const submit = memberSupportForm.querySelector('button[type="submit"]');
    if (!supabase || !amoraAuthenticated) {
      if (status) status.textContent = "Please sign in before sending a support request.";
      return;
    }
    const formData = new FormData(memberSupportForm);
    const category = String(formData.get("category") || "");
    const subject = String(formData.get("subject") || "").trim();
    const message = String(formData.get("message") || "").trim();
    if (subject.length < 4 || subject.length > 100 || message.length < 15 || message.length > 3000) {
      if (status) status.textContent = "Check the subject and message lengths, then try again.";
      return;
    }
    submit.disabled = true;
    if (status) status.textContent = "Sending your request…";
    try {
      const { data: userData, error: userError } = await supabase.auth.getUser();
      if (userError || !userData.user) throw userError || new Error("Please sign in again.");
      const { error } = await supabase.from("amora_support_tickets").insert({
        user_id: userData.user.id,
        category,
        subject,
        message
      });
      if (error) throw error;
      memberSupportForm.reset();
      if (status) status.textContent = "Your support request has been sent.";
      showToast("Support request sent.");
      await loadMySupportTickets(userData.user);
    } catch (error) {
      if (status) status.textContent = "We could not send your request. Please try again later.";
      showToast(error.message || "Could not send support request.");
    } finally {
      submit.disabled = false;
    }
  });
}

async function loadAdminDashboard() {
  const hasDashboardAccess = amoraAuthenticated && (amoraIsAdmin || amoraCanViewAnalytics || amoraCanReviewReports || amoraCanHandleSupport);
  if (!hasDashboardAccess) {
    showToast("Amora staff access is required.");
    navigate("discover");
    return;
  }

  const analyticsPanel = document.getElementById("adminAnalyticsPanel");
  const settingsPanel = document.getElementById("adminSettingsPanel");
  const reportsPanel = document.getElementById("adminReportsPanel");
  const supportPanel = document.getElementById("adminSupportPanel");
  const settingsBox = document.getElementById("adminSettingsList");
  const reportsBox = document.getElementById("adminReportsList");
  if (!settingsBox || !reportsBox) return;

  if (analyticsPanel) analyticsPanel.hidden = !(amoraIsAdmin || amoraCanViewAnalytics);
  if (settingsPanel) settingsPanel.hidden = !amoraIsAdmin;
  if (reportsPanel) reportsPanel.hidden = !(amoraIsAdmin || amoraCanReviewReports);
  if (supportPanel) supportPanel.hidden = !(amoraIsAdmin || amoraCanHandleSupport);

  if (amoraIsAdmin || amoraCanViewAnalytics) await loadAdminAnalytics();
  await loadAdminStaff();
  if (amoraIsAdmin || amoraCanHandleSupport) await loadAdminSupportTickets();
  settingsBox.textContent = amoraIsAdmin ? "Loading settings…" : "Owner-only settings.";
  reportsBox.textContent = amoraIsAdmin || amoraCanReviewReports ? "Loading reports…" : "Report review access is not assigned.";

  const [settingsResult, reportsResult] = await Promise.all([
    amoraIsAdmin ? supabase.rpc("admin_list_amora_settings") : Promise.resolve({ data: [], error: null }),
    (amoraIsAdmin || amoraCanReviewReports) ? supabase.rpc("admin_list_member_reports") : Promise.resolve({ data: [], error: null })
  ]);
  if (settingsResult.error) {
    settingsBox.textContent = "Could not load administrator settings.";
    console.error("Admin settings error:", settingsResult.error);
    showToast(settingsResult.error.message || "Could not load admin settings.");
  } else {
    settingsBox.replaceChildren();
    const labels = {
      discover_enabled: "Discover",
      moments_enabled: "Moments",
      communities_enabled: "Community",
      group_dates_enabled: "Group dates",
      events_enabled: "Events",
      music_enabled: "Music",
      premium_memberships_enabled: "Premium memberships",
      maintenance_mode: "Maintenance mode"
    };
    for (const setting of settingsResult.data || []) {
      const row = document.createElement("label");
      row.className = "admin-setting-row";
      const copy = document.createElement("span");
      const title = document.createElement("strong");
      title.textContent = labels[setting.setting_key] || setting.setting_key;
      copy.append(title);
      const toggle = document.createElement("input");
      toggle.type = "checkbox";
      toggle.checked = setting.setting_value === true;
      toggle.setAttribute("aria-label", `Enable ${labels[setting.setting_key] || setting.setting_key}`);
      toggle.addEventListener("change", async () => {
        const nextValue = toggle.checked;
        if (setting.setting_key === "maintenance_mode" && nextValue &&
            !window.confirm("Enable maintenance mode? Members will be blocked from normal app features until you turn it off.")) {
          toggle.checked = false;
          return;
        }
        toggle.disabled = true;
        try {
          const { error } = await supabase.rpc("admin_update_amora_setting", {
            p_setting_key: setting.setting_key,
            p_setting_value: nextValue
          });
          if (error) throw error;
          showToast(`${labels[setting.setting_key] || setting.setting_key} updated.`);
          await loadAdminDashboard();
        } catch (error) {
          toggle.checked = !nextValue;
          toggle.disabled = false;
          showToast(error.message || "Could not update this setting.");
        }
      });
      row.append(copy, toggle);
      settingsBox.append(row);
    }
    if (!settingsBox.childElementCount) settingsBox.textContent = "No settings are available.";
  }

  if (reportsResult.error) {
    reportsBox.textContent = "Could not load moderation reports.";
    console.error("Admin reports error:", reportsResult.error);
    showToast(reportsResult.error.message || "Could not load moderation reports.");
  } else {
    reportsBox.replaceChildren();
    const reports = reportsResult.data || [];
    if (!reports.length) {
      reportsBox.textContent = "No pending or reviewing reports.";
    }
    for (const report of reports) {
      const card = document.createElement("article");
      card.className = "admin-report-card";
      const heading = document.createElement("h3");
      heading.textContent = report.reported_display_name || report.reported_username || "Reported member";
      const reporter = document.createElement("small");
      reporter.textContent = `Reported by ${report.reporter_display_name || report.reporter_username || "a member"}`;
      const reason = document.createElement("p");
      reason.className = "admin-report-reason";
      reason.textContent = `${report.reason} · ${report.status}`;
      const details = document.createElement("p");
      details.textContent = report.details || "No additional details supplied.";
      const note = document.createElement("textarea");
      note.maxLength = 500;
      note.rows = 2;
      note.placeholder = "Internal review note (optional)";
      const actions = document.createElement("div");
      actions.className = "admin-report-actions";
      for (const [label, status] of [["Mark reviewing","reviewing"],["Resolve","resolved"],["Dismiss","dismissed"]]) {
        const button = document.createElement("button");
        button.type = "button";
        button.className = status === "resolved" ? "btn primary" : "btn secondary";
        button.textContent = label;
        button.addEventListener("click", async () => {
          button.disabled = true;
          try {
            const { error } = await supabase.rpc("admin_review_member_report", {
              p_report_id: report.report_id,
              p_status: status,
              p_review_note: note.value.trim() || null
            });
            if (error) throw error;
            showToast(`Report ${status}.`);
            await loadAdminDashboard();
          } catch (error) {
            button.disabled = false;
            showToast(error.message || "Could not update this report.");
          }
        });
        actions.append(button);
      }
      card.append(heading, reporter, reason, details, note, actions);
      reportsBox.append(card);
    }
  }

  const contentReportsPanel = document.getElementById("adminContentReportsPanel");
  const contentReportsBox = document.getElementById("adminContentReportsList");
  if (contentReportsPanel) contentReportsPanel.hidden = !(amoraIsAdmin || amoraCanReviewReports);
  if (contentReportsBox) {
    if (!(amoraIsAdmin || amoraCanReviewReports)) {
      contentReportsBox.textContent = "Content report review access is not assigned.";
    } else {
      contentReportsBox.textContent = "Loading content reports…";
      const { data: contentReports, error: contentReportsError } = await supabase.rpc("admin_list_content_reports");
      if (contentReportsError) {
        contentReportsBox.textContent = "Could not load content reports.";
        console.error("Admin content reports error:",contentReportsError);
      } else {
        contentReportsBox.replaceChildren();
        if (!contentReports?.length) {
          contentReportsBox.textContent = "No pending or reviewing content reports.";
        }
        const typeLabels = {
          community_post:"Community post",
          event:"Event",
          group_date:"Group date",
          music_share:"Music share"
        };
        for (const report of contentReports || []) {
          const card = document.createElement("article");
          card.className = "admin-report-card";
          const contentResult = await supabase.rpc("admin_get_reported_content", { p_report_id: report.report_id });
          const contentDetail = contentResult.error ? null : (contentResult.data || [])[0];
          const heading = document.createElement("h3");
          heading.textContent = `${typeLabels[report.target_type] || "Content"} · ${contentDetail?.content_title || "Reported item"}`;
          const reporter = document.createElement("small");
          reporter.textContent = `Reported by ${report.reporter_display_name || report.reporter_username || "a member"} · ${report.reported_display_name || report.reported_username || "Deleted member"}`;
          const reason = document.createElement("p");
          reason.className = "admin-report-reason";
          reason.textContent = `${report.reason} · ${report.status}`;
          const context = document.createElement("p");
          context.textContent = contentDetail?.context || "Content context unavailable.";
          const body = document.createElement("p");
          body.textContent = contentDetail?.content_body || report.details || "No content details available.";
          const details = document.createElement("small");
          details.textContent = report.details || "No additional report details supplied.";
          card.append(heading,reporter,reason,context,body,details);
          if (contentDetail?.content_link) {
            const link = document.createElement("a");
            link.href = contentDetail.content_link;
            link.target = "_blank";
            link.rel = "noopener noreferrer";
            link.textContent = "Open reported music link";
            card.append(link);
          }
          if (contentResult.error) {
            const unavailable = document.createElement("small");
            unavailable.textContent = "Content detail could not be loaded; the report metadata remains available.";
            card.append(unavailable);
          }
          const note = document.createElement("textarea");
          note.maxLength = 500;
          note.rows = 2;
          note.placeholder = "Internal review note (optional)";
          const actions = document.createElement("div");
          actions.className = "admin-report-actions";
          for (const [label,status] of [["Mark reviewing","reviewing"],["Resolve","resolved"],["Dismiss","dismissed"]]) {
            const button = document.createElement("button");
            button.type = "button";
            button.className = status === "resolved" ? "btn primary" : "btn secondary";
            button.textContent = label;
            button.addEventListener("click",async()=>{
              button.disabled=true;
              try {
                const {error}=await supabase.rpc("admin_review_member_report",{
                  p_report_id:report.report_id,
                  p_status:status,
                  p_review_note:note.value.trim() || null
                });
                if(error) throw error;
                showToast(`Content report ${status}.`);
                await loadAdminDashboard();
              } catch(error) {
                button.disabled=false;
                showToast(error.message || "Could not update this content report.");
              }
            });
            actions.append(button);
          }
          card.append(note,actions);
          contentReportsBox.append(card);
        }
      }
    }
  }

  const capturedPanel = document.getElementById("adminCapturedPaymentsPanel");
  const capturedList = document.getElementById("adminCapturedPaymentsList");
  if (capturedPanel) capturedPanel.hidden = !amoraIsAdmin;
  if (capturedList) {
    if (!amoraIsAdmin) {
      capturedList.textContent = "Owner administrator access required.";
    } else {
      capturedList.textContent = "Loading captured payments…";
      const {data:capturedPayments,error:capturedError}=await supabase.rpc("admin_list_captured_unapplied_payments");
      if(capturedError) {
        capturedList.textContent = "Could not load captured payments needing reconciliation.";
        console.error("Captured payment reconciliation error:",capturedError);
      } else {
        capturedList.replaceChildren();
        if(!capturedPayments?.length) {
          capturedList.textContent = "No captured-but-unapplied membership payments.";
        }
        const formatKes = amount => new Intl.NumberFormat("en-KE",{style:"currency",currency:"KES",maximumFractionDigits:0}).format(Number(amount)||0);
        for(const payment of capturedPayments||[]) {
          const card=document.createElement("article");
          card.className="admin-report-card";
          const heading=document.createElement("h3");
          const paymentKind=payment.payment_kind==="skin" ? "Legacy skin" : "Membership";
          heading.textContent=`${paymentKind} · ${String(payment.plan_or_skin||"Payment").toUpperCase()} · ${formatKes(payment.amount_kes)}`;
          const reference=document.createElement("p");
          reference.textContent=`Paystack reference: ${payment.reference}`;
          const meta=document.createElement("small");
          const paidAt=payment.paid_at ? new Date(payment.paid_at).toLocaleString() : "Payment time unavailable";
          meta.textContent=`${payment.provider||"Payment provider"} · ${payment.currency||"KES"} · ${paidAt}`;
          const note=document.createElement("p");
          note.textContent="Payment was captured but no membership or skin entitlement was applied. Verify this reference with the provider before taking any action.";
          card.append(heading,reference,meta,note);
          capturedList.append(card);
        }
      }
    }
  }
}

document.getElementById("adminRefreshButton")?.addEventListener("click", loadAdminDashboard);
document.getElementById("adminAnalyticsRange")?.addEventListener("change", loadAdminAnalytics);
document.getElementById("adminSupportStatus")?.addEventListener("change", loadAdminSupportTickets);

async function loadMemberMembershipBadge(user) {
  const profileBadge = document.getElementById("profileMembershipBadge");
  if (!user || !supabase) {
    if (profileBadge) {
      profileBadge.textContent = "FREE MEMBER";
      profileBadge.className = "membership-badge free-badge";
    }
    return;
  }

  try {
    const { data: subscriptions, error } = await supabase
      .from("membership_subscriptions")
      .select("plan, current_period_start, current_period_end")
      .eq("user_id", user.id)
      .eq("status", "active")
      .order("current_period_end", { ascending: false, nullsFirst: false });

    if (error) throw error;

    const now = Date.now();
    const activeSubscription = (subscriptions || []).find(subscription => {
      const startsAt = subscription.current_period_start
        ? Date.parse(subscription.current_period_start) : 0;
      const endsAt = subscription.current_period_end
        ? Date.parse(subscription.current_period_end) : Infinity;
      return startsAt <= now && endsAt > now;
    });
    const currentPlan = activeSubscription?.plan || "free";

    if (profileBadge) {
      profileBadge.textContent = currentPlan.toUpperCase() + " MEMBER";
      profileBadge.className = "membership-badge " + currentPlan + "-badge";
    }
  } catch (error) {
    console.error("Membership badge loading error:", error);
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
    .on(
      "postgres_changes",
      {
        event: "UPDATE",
        schema: "public",
        table: "messages",
        filter: `conversation_id=eq.${conversationId}`
      },
      async payload => {
        if (activeConversationId !== conversationId) return;
        if (payload.new.sender_id !== activeChatUserId || !payload.new.read_at) return;
        await loadConversationMessages(conversationId, { id: activeChatUserId });
      }
    )
    .subscribe();
}

async function loadConversationMessages(conversationId, user) {
  const messagesBox = document.getElementById("chatMessages");
  if (!messagesBox) return;

  messagesBox.replaceChildren();

  const { data: messages, error } = await supabase
    .from("messages")
    .select("id, sender_id, body, created_at, message_type, media_path, media_mime_type, duration_seconds, read_at")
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

  for (const message of messages) {
    const item = document.createElement("article");
    item.className = message.sender_id === user.id
      ? "chat-message sent"
      : "chat-message received";

    if (["image", "video", "voice"].includes(message.message_type) && message.media_path) {
      const { data: signed, error: signedError } = await supabase
        .storage.from("chat-media")
        .createSignedUrl(message.media_path, 3600);
      if (signedError || !signed?.signedUrl) {
        const unavailable = document.createElement("p");
        unavailable.className = "chat-media-unavailable";
        unavailable.textContent = "Attachment unavailable";
        item.append(unavailable);
      } else if (message.message_type === "image") {
        const media = document.createElement("img");
        media.className = "chat-message-image";
        media.src = signed.signedUrl;
        media.alt = "Photo attachment";
        media.loading = "lazy";
        item.append(media);
      } else if (message.message_type === "video") {
        const media = document.createElement("video");
        media.className = "chat-message-video";
        media.src = signed.signedUrl;
        media.controls = true;
        media.preload = "metadata";
        item.append(media);
      } else {
        const media = document.createElement("audio");
        media.className = "chat-message-audio";
        media.src = signed.signedUrl;
        media.controls = true;
        media.preload = "none";
        item.append(media);
        if (message.duration_seconds) {
          const duration = document.createElement("small");
          duration.className = "chat-media-duration";
          duration.textContent = `${message.duration_seconds}s voice message`;
          item.append(duration);
        }
      }
    } else {
      const body = document.createElement("p");
      body.className = message.message_type === "sticker" ? "chat-message-sticker" : "";
      body.textContent = message.body;
      item.append(body);
    }

    const messageReactions = (reactions || []).filter(reaction => reaction.message_id === message.id);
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
            : await supabase.from("message_reactions").insert({ message_id: message.id, user_id: user.id, emoji });
          if (result.error) throw result.error;
          await loadConversationMessages(conversationId, user);
        } catch (reactionError) {
          showToast(reactionError.message || "Could not update reaction.");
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
        openConversation(conversationId, memberName, user, profile?.avatar_url || "");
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
  if (conversationSearch) conversationSearch.value = messageSearchHeader.value;
  filterAmoraConversations(messageSearchHeader.value);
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
// PRIVATE CHAT MEDIA AND VOICE MESSAGES
async function uploadChatMedia(file, messageType, durationSeconds = null, conversationIdOverride = null) {
  const conversationId = conversationIdOverride || activeConversationId;
  if (!authReady || !conversationId || !file) return;
  const { data: { user }, error: userError } = await supabase.auth.getUser();
  if (userError) throw userError;
  if (!user) throw new Error("Please log in again.");

  const mimeType = (file.type || "application/octet-stream").split(";")[0].toLowerCase();
  const allowed = ["image/jpeg","image/png","image/webp","image/gif","video/mp4","video/webm","video/quicktime","audio/webm","audio/mp4"];
  if (!allowed.includes(mimeType)) throw new Error("This chat attachment format is not supported.");
  const extension = (file.name.split(".").pop() || (messageType === "voice" ? (mimeType === "audio/mp4" ? "m4a" : "webm") : "bin"))
    .toLowerCase().replace(/[^a-z0-9]/g, "").slice(0, 8) || "bin";
  const path = `${conversationId}/${user.id}/${crypto.randomUUID()}.${extension}`;
  const { error: uploadError } = await supabase.storage.from("chat-media").upload(path, file, {
    cacheControl: "3600",
    contentType: mimeType,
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
    media_mime_type: mimeType,
    duration_seconds: durationSeconds
  });
  if (insertError) {
    const { error: cleanupError } = await supabase.storage.from("chat-media").remove([path]);
    if (cleanupError) console.warn("Could not clean up failed chat upload:", cleanupError.message);
    throw insertError;
  }
  if (activeConversationId === conversationId) await loadConversationMessages(conversationId, user);
}

const chatMediaInput = document.getElementById("chatMediaInput");
const chatAttachButton = document.getElementById("chatAttachButton");
const voiceMessageButton = document.getElementById("voiceMessageButton");

chatAttachButton?.addEventListener("click", () => {
  if (!activeConversationId) {
    showToast("Open a conversation first.");
    return;
  }
  chatMediaInput?.click();
});

chatMediaInput?.addEventListener("change", async () => {
  const file = chatMediaInput.files?.[0];
  const conversationId = activeConversationId;
  chatMediaInput.value = "";
  if (!file || !conversationId) return;

  const imageTypes = ["image/jpeg","image/png","image/webp","image/gif"];
  const videoTypes = ["video/mp4","video/webm","video/quicktime"];
  const mimeType = (file.type || "").split(";")[0].toLowerCase();
  const kind = imageTypes.includes(mimeType) ? "image" : videoTypes.includes(mimeType) ? "video" : "";
  if (!kind) {
    showToast("Use a JPG, PNG, WEBP, GIF, MP4, WEBM or MOV file.");
    return;
  }
  if (file.size > 20 * 1024 * 1024) {
    showToast("Photos and videos must be 20 MB or smaller.");
    return;
  }

  if (chatAttachButton) chatAttachButton.disabled = true;
  try {
    await uploadChatMedia(file, kind, null, conversationId);
    showToast(kind === "image" ? "Photo sent." : "Video sent.");
  } catch (error) {
    console.error("Chat attachment error:", error);
    showToast(error.message || "Could not send attachment.");
  } finally {
    if (chatAttachButton) chatAttachButton.disabled = false;
  }
});

let amoraVoiceRecorder = null;
let amoraVoiceStream = null;
let amoraVoiceChunks = [];
let amoraVoiceStartedAt = 0;
let amoraVoiceStopTimer = null;

voiceMessageButton?.addEventListener("click", async () => {
  if (amoraVoiceRecorder?.state === "recording") {
    amoraVoiceRecorder.stop();
    voiceMessageButton.disabled = true;
    voiceMessageButton.textContent = "…";
    return;
  }
  if (!activeConversationId) {
    showToast("Open a conversation first.");
    return;
  }
  if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder === "undefined") {
    showToast("Voice recording is not supported by this browser.");
    return;
  }

  const conversationId = activeConversationId;
  try {
    amoraVoiceStream = await navigator.mediaDevices.getUserMedia({ audio: true });
    const mimeType = ["audio/webm;codecs=opus","audio/webm","audio/mp4"]
      .find(type => MediaRecorder.isTypeSupported(type));
    amoraVoiceRecorder = new MediaRecorder(amoraVoiceStream, mimeType ? { mimeType } : undefined);
    amoraVoiceChunks = [];
    amoraVoiceStartedAt = Date.now();
    amoraVoiceRecorder.addEventListener("dataavailable", event => {
      if (event.data.size) amoraVoiceChunks.push(event.data);
    });
    amoraVoiceRecorder.addEventListener("stop", async () => {
      clearTimeout(amoraVoiceStopTimer);
      amoraVoiceStream?.getTracks().forEach(track => track.stop());
      amoraVoiceStream = null;
      const seconds = Math.min(120, Math.max(1, Math.round((Date.now() - amoraVoiceStartedAt) / 1000)));
      const blob = new Blob(amoraVoiceChunks, { type: (amoraVoiceRecorder?.mimeType || "audio/webm").split(";")[0] });
      try {
        if (blob.size > 10 * 1024 * 1024) throw new Error("Voice messages must be 10 MB or smaller.");
        const audioType = blob.type === "audio/mp4" ? "audio/mp4" : "audio/webm";
        const extension = audioType === "audio/mp4" ? "m4a" : "webm";
        const voiceFile = new File([blob], `voice-message.${extension}`, { type: audioType });
        await uploadChatMedia(voiceFile, "voice", seconds, conversationId);
        showToast("Voice message sent.");
      } catch (error) {
        showToast(error.message || "Could not send voice message.");
      } finally {
        voiceMessageButton.disabled = false;
        voiceMessageButton.textContent = "🎙";
        amoraVoiceRecorder = null;
        amoraVoiceChunks = [];
      }
    }, { once: true });
    amoraVoiceRecorder.start();
    voiceMessageButton.textContent = "■";
    voiceMessageButton.title = "Stop recording";
    amoraVoiceStopTimer = setTimeout(() => {
      if (amoraVoiceRecorder?.state === "recording") amoraVoiceRecorder.stop();
    }, 120000);
    showToast("Recording… tap the button again to send.");
  } catch (error) {
    amoraVoiceStream?.getTracks().forEach(track => track.stop());
    amoraVoiceStream = null;
    voiceMessageButton.disabled = false;
    voiceMessageButton.textContent = "🎙";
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
// AMORA NOTIFICATIONS
async function loadNotifications(user) {
  const list = document.getElementById("notificationsList");

  if (!list || !user || !supabase) return;

  list.replaceChildren();

  const { data, error } = await supabase
    .from("notifications")
    .select("id, title, body, created_at, read_at")
    .eq("user_id", user.id)
    .order("created_at", { ascending: false })
    .limit(20);

  if (error) {
    console.error("Notifications error:", error);
    showToast("Could not load notifications.");
    return;
  }

  if (!data || data.length === 0) {
    list.textContent = "You have no notifications yet.";
    return;
  }

  data.forEach(notification => {
    const item = document.createElement("article");
    item.className = "notification-item";

    const title = document.createElement("h4");
    title.textContent = notification.title;

    const body = document.createElement("p");
    body.textContent = notification.body;

    const date = document.createElement("small");
    date.textContent = new Date(
      notification.created_at
    ).toLocaleString();

    item.append(title, body, date);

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
      });

      item.append(button);
    }

    list.append(item);
  });
}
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
      .select("id, user_id, media_path, media_type, caption, created_at")
      .order("created_at", { ascending: false })
      .limit(30);

    if (error) throw error;

    if (!moments || moments.length === 0) {
      status.textContent = "No Moments yet. Be the first to share one!";
      return;
    }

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
card.dataset.mediaType = moment.media_type;
card.dataset.userId = moment.user_id;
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

// PROFILE GALLERY AND VOICE INTRODUCTION
const profileGalleryInput = document.getElementById("profileGalleryInput");
const profileVoiceIntroInput = document.getElementById("profileVoiceIntro");

async function getProfileVoiceDuration(file) {
  const objectUrl = URL.createObjectURL(file);
  try {
    return await new Promise((resolve, reject) => {
      const audio = new Audio();
      audio.preload = "metadata";
      audio.onloadedmetadata = () => resolve(audio.duration);
      audio.onerror = () => reject(new Error("Could not read the voice introduction audio."));
      audio.src = objectUrl;
    });
  } finally {
    URL.revokeObjectURL(objectUrl);
  }
}

profileGalleryInput?.addEventListener("change", async () => {
  const files = Array.from(profileGalleryInput.files || []);
  profileGalleryInput.value = "";
  if (!files.length) return;

  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please sign in again.");

    const { data: existing, error: lookupError } = await supabase
      .from("member_profile_gallery")
      .select("position")
      .eq("user_id", user.id);
    if (lookupError) throw lookupError;
    const usedPositions = new Set((existing || []).map(row => row.position));
    if (usedPositions.size + files.length > 12) {
      throw new Error("Your profile gallery can contain up to 12 extra photos.");
    }

    const allowedTypes = ["image/jpeg","image/png","image/webp"];
    for (const file of files) {
      if (!allowedTypes.includes(file.type)) throw new Error("Use JPG, PNG or WEBP photos.");
      if (file.size > 5 * 1024 * 1024) throw new Error("Each gallery photo must be 5 MB or smaller.");

      let position = 0;
      while (usedPositions.has(position) && position < 12) position++;
      if (position >= 12) throw new Error("Your profile gallery is full.");
      const extension = file.type === "image/jpeg" ? "jpg" : file.type.split("/")[1];
      const path = `${user.id}/gallery/${crypto.randomUUID()}.${extension}`;
      const { error: uploadError } = await supabase.storage.from("profile-media").upload(path, file, {
        contentType: file.type,
        upsert: false
      });
      if (uploadError) throw uploadError;

      const { error: rowError } = await supabase.from("member_profile_gallery").insert({
        user_id: user.id,
        storage_path: path,
        caption: "",
        position: position
      });
      if (rowError) {
        const { error: cleanupError } = await supabase.storage.from("profile-media").remove([path]);
        if (cleanupError) console.warn("Failed gallery upload cleanup:", cleanupError.message);
        throw rowError;
      }
      usedPositions.add(position);
    }

    await loadMyProfileMedia(user);
    showToast("Profile gallery updated.");
  } catch (error) {
    console.error("Profile gallery upload error:", error);
    showToast(error.message || "Could not upload gallery photos.");
  }
});

profileVoiceIntroInput?.addEventListener("change", async () => {
  const file = profileVoiceIntroInput.files?.[0];
  profileVoiceIntroInput.value = "";
  if (!file) return;

  let uploadedPath = null;
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Please sign in again.");

    const mimeType = (file.type || "").split(";")[0].toLowerCase();
    if (!["audio/webm","audio/ogg","audio/mpeg","audio/mp4"].includes(mimeType)) {
      throw new Error("Use WEBM, OGG, MP3 or M4A audio.");
    }
    if (file.size > 5 * 1024 * 1024) throw new Error("Your voice introduction must be 5 MB or smaller.");
    const duration = await getProfileVoiceDuration(file);
    if (!Number.isFinite(duration) || duration <= 0 || duration > 30) {
      throw new Error("Your voice introduction must be 30 seconds or shorter.");
    }

    const { data: existing, error: lookupError } = await supabase
      .from("member_profile_public_details")
      .select("voice_intro_path")
      .eq("user_id", user.id)
      .maybeSingle();
    if (lookupError) throw lookupError;

    const extension = mimeType === "audio/mpeg" ? "mp3" : mimeType === "audio/mp4" ? "m4a" : mimeType.split("/")[1];
    uploadedPath = `${user.id}/voice-intro/${crypto.randomUUID()}.${extension}`;
    const { error: uploadError } = await supabase.storage.from("profile-media").upload(uploadedPath, file, {
      contentType: mimeType,
      upsert: false
    });
    if (uploadError) throw uploadError;

    const { error: saveError } = await supabase
      .from("member_profile_public_details")
      .upsert({ user_id: user.id, voice_intro_path: uploadedPath }, { onConflict: "user_id" });
    if (saveError) {
      const { error: cleanupError } = await supabase.storage.from("profile-media").remove([uploadedPath]);
      if (cleanupError) console.warn("Voice intro upload cleanup failed:", cleanupError.message);
      uploadedPath = null;
      throw saveError;
    }

    uploadedPath = null;
    if (existing?.voice_intro_path) {
      const { error: oldCleanupError } = await supabase.storage.from("profile-media").remove([existing.voice_intro_path]);
      if (oldCleanupError) console.warn("Old voice intro cleanup failed:", oldCleanupError.message);
    }
    await loadMyProfileMedia(user);
    showToast("Voice introduction saved.");
  } catch (error) {
    if (uploadedPath) {
      const { error: cleanupError } = await supabase.storage.from("profile-media").remove([uploadedPath]);
      if (cleanupError) console.warn("Voice intro rollback failed:", cleanupError.message);
    }
    console.error("Voice introduction upload error:", error);
    showToast(error.message || "Could not save your voice introduction.");
  }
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
    await loadMemberMembershipBadge(user);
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

function startAmoraActivityHeartbeat() {
  if (!supabase || !amoraAuthenticated) return;
  const recordActivity = async () => {
    const { error } = await supabase.rpc("record_amora_member_activity");
    if (error) console.warn("Amora activity heartbeat unavailable:", error.message);
  };
  void recordActivity();
  if (!amoraActivityHeartbeat) {
    amoraActivityHeartbeat = window.setInterval(recordActivity, 60000);
  }
}

async function startPresence(user) {
  if (!user || !supabase) return;
  // Activity tracking must not depend on Realtime presence being available.
  startAmoraActivityHeartbeat();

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
function renderAmoraPreviewDemo() {
  const setText = (id, value) => {
    const element = document.getElementById(id);
    if (element) element.textContent = value;
  };
  const addDemoCard = (parentId, className, titleText, metaText, bodyText, actionText = "") => {
    const parent = document.getElementById(parentId);
    if (!parent) return;
    const card = document.createElement("article");
    card.className = className;
    const title = document.createElement("h3");
    title.textContent = titleText;
    const meta = document.createElement("small");
    meta.textContent = metaText;
    const body = document.createElement("p");
    body.textContent = bodyText;
    card.append(title, meta, body);
    if (actionText) {
      const action = document.createElement("button");
      action.type = "button";
      action.className = "btn secondary";
      action.textContent = actionText;
      action.disabled = true;
      card.append(action);
    }
    parent.append(card);
  };

  setText("discoverStatus", "Demo preview — sample profiles only. Real member data is not connected.");
  const profileGrid = document.getElementById("profileGrid");
  if (profileGrid) {
    profileGrid.replaceChildren();
    addDemoCard("profileGrid","community-card","Amina K.","Nairobi · Sample profile","Enjoys music, travel and meaningful conversations.");
    addDemoCard("profileGrid","community-card","Brian M.","Mombasa · Sample profile","Into fitness, food and weekend adventures.");
    addDemoCard("profileGrid","community-card","Wanjiku N.","Kisumu · Sample profile","Loves books, art and discovering new places.");
  }
  setText("profileDisplayNameHeading","Demo Member");
  setText("profileUsernameHeading","@amora_demo");
  setText("profileMembershipBadge","PLUS · DEMO");
  const invitees = document.getElementById("groupDateInvitees");
  if (invitees) {
    invitees.replaceChildren();
    for (const name of ["Amina K.", "Brian M.", "Wanjiku N."]) {
      const label = document.createElement("label");
      label.className = "group-date-invitee";
      const input = document.createElement("input");
      input.type = "checkbox";
      input.disabled = true;
      const span = document.createElement("span");
      span.textContent = name;
      label.append(input, span);
      invitees.append(label);
    }
  }
  const groupDates = document.getElementById("groupDateList");
  if (groupDates) {
    groupDates.replaceChildren();
    addDemoCard("groupDateList","group-date-card","Coffee & conversation","Nairobi · Sample date · Planned","A relaxed public meetup with a few matched members.","Demo action disabled");
    addDemoCard("groupDateList","group-date-card","Sunday brunch","Mombasa · Sample date · Invitation","A friendly brunch plan. Sample invitation only.","Demo action disabled");
  }

  const communities = document.getElementById("communityList");
  if (communities) {
    communities.replaceChildren();
    addDemoCard("communityList","community-card","Anime & Movie Fans","Movies & Anime · Sample community","Share recommendations, favourite characters and movie nights.","Join disabled in preview");
    addDemoCard("communityList","community-card","Travel & Adventure","Travel · 128 sample members","Talk about destinations, trips and new experiences.","Join disabled in preview");
    addDemoCard("communityList","community-card","Foodies Corner","Food & Cooking · 86 sample members","Recipes, restaurants and favourite meals.","Join disabled in preview");
  }

  const events = document.getElementById("eventList");
  if (events) {
    events.replaceChildren();
    addDemoCard("eventList","event-card","Nairobi sunset walk","Outdoor & Adventure · Nairobi · Sample event","Meet new people for a relaxed group walk in a public place.","RSVP disabled in preview");
    addDemoCard("eventList","event-card","Coffee & board games","Social & Coffee · Nairobi · Sample event","A casual afternoon of coffee and board games.","RSVP disabled in preview");
  }

  const music = document.getElementById("musicFeed");
  if (music) {
    music.replaceChildren();
    addDemoCard("musicFeed","music-share-card","Golden Hour","JVKE · Sample member","A bright, feel-good track shared with the community.");
    addDemoCard("musicFeed","music-share-card","Calm Down","Rema · Sample member","A favourite for a relaxed playlist.");
    addDemoCard("musicFeed","music-share-card","Essence","Wizkid · Sample member","A sample music share. No external link is connected.");
  }

  const notifications = document.getElementById("notificationsList");
  if (notifications) {
    notifications.replaceChildren();
    addDemoCard("notificationsList","community-card","Welcome to Amora","Sample notification","This is how updates and invitations will appear.");
  }
  const moments = document.getElementById("momentsFeed");
  if (moments) {
    moments.replaceChildren();
    addDemoCard("momentsFeed","community-card","Moments preview","Sample post","Member moments will appear here after a real sign-in.");
  }
  const conversations = document.getElementById("conversationsList");
  if (conversations) {
    conversations.replaceChildren();
    addDemoCard("conversationsList","community-card","Sample conversation","Demo only","Real messages are never loaded in preview.");
  }
}

async function startAuth() {
  // Vercel branch previews must never connect to the live production Supabase project.
  // Only the canonical production hostname is allowed to initialize the live client.
  if (window.location.hostname !== "amoraconnect.vercel.app") {
    authReady = true;
    amoraPreviewMode = true;
    document.body.classList.add("amora-read-only-preview");
    const previewNotice = document.getElementById("previewModeNotice");
    if (previewNotice) {
      previewNotice.hidden = false;
      previewNotice.textContent = "Demo preview: sample content only. Sign-in, messaging, posting, RSVPs, account changes and payments are disabled. This preview never connects to the live database.";
    }
    // A synthetic UI-only identity opens the member pages without creating a session
    // or initializing Supabase. All data shown below is static sample content.
    updateAmoraAccess({ id: "preview-demo" });
    document.querySelectorAll('[data-page="signup"], [data-page="login"]').forEach(control => {
      control.hidden = true;
      control.setAttribute("aria-hidden", "true");
    });
    document.querySelectorAll("form input, form textarea, form select, form button, .plan-card button").forEach(control => {
      control.disabled = true;
    });
    document.querySelectorAll("button:not([data-page]):not(#installAppButton):not(#menuToggle)").forEach(control => {
      control.disabled = true;
    });
    navigate("discover");
    renderAmoraPreviewDemo();
    return;
  }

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
    if (session?.user) await refreshAmoraAdminAccess(session.user);
    let savedPage = "home";
    try {
      savedPage = localStorage.getItem("amoraLastPage") || "home";
    } catch (error) {
      console.warn("Could not restore the last Amora page.", error);
    }
    const memberPublicPages = ["home", "login", "signup"];
    const pageToRestore = session?.user
      ? (memberPublicPages.includes(savedPage) ? "discover" : savedPage)
      : (memberPublicPages.includes(savedPage) ? savedPage : "home");
    navigate(pageToRestore);
    if (session?.user) {
      showToast("You're signed in to Amora.");
    }

    await loadDiscover(session?.user || null);
    if (session?.user) {
  await startPresence(session.user);
    }
    await loadMemberMembershipBadge(session?.user || null);
    if (session?.user) {
  await loadMatchedConversations(session.user);
    }
    await loadMyProfile(session?.user || null);
    await loadProfileSkins(session?.user || null);
    await loadMoments(session?.user || null);
    await loadMySupportTickets(session?.user || null);
    await verifyMembershipPayment();

    supabase.auth.onAuthStateChange((event, sessionNow) => {
      if (event === "SIGNED_OUT") {
        if (amoraActivityHeartbeat) window.clearInterval(amoraActivityHeartbeat);
        amoraActivityHeartbeat = null;
        updateAmoraAccess(null);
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
        loadMySupportTickets(null);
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
        refreshAmoraAdminAccess(sessionNow.user);
        navigate("discover");
        startPresence(sessionNow.user);
        showToast("Welcome to Amora.");
        loadDiscover(sessionNow.user);
        loadMyProfile(sessionNow.user);
        loadMemberMembershipBadge(sessionNow.user);
        loadMatchedConversations(sessionNow.user);
        loadProfileSkins(sessionNow.user);
        loadMoments(sessionNow.user);
        loadMySupportTickets(sessionNow.user);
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
     .register("./service-worker.js?v=31") 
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
