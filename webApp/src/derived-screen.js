import {
  DerivedWalletStore,
  recreateChild,
  recoveryCard,
  compareReferences,
  childPath,
} from "./derived-wallets.js";
export function derivedScreen({ main, wallet, showQR, isCurrent }) {
  const section = document.createElement("section");
  main.append(section);
  const node = (tag, text, parent = section) => {
    const e = document.createElement(tag);
    if (text) e.textContent = text;
    parent.append(e);
    return e;
  };
  const button = (text, action, parent = section) => {
    const b = node("md-outlined-button", text, parent);
    b.onclick = action;
    return b;
  };
  const input = (label, type = "text", parent = section) => {
    const id = `bip85-${label.replace(/\W/g, "")}`;
    const l = node("label", label, parent);
    l.htmlFor = id;
    const e = node(type === "checkbox" ? "md-switch" : "input", null, parent);
    e.id = id;
    if (type !== "checkbox") e.type = type;
    else e.setAttribute("aria-label", label);
    e.autocomplete = "off";
    return e;
  };
  node(
    "p",
    "Create a separate recovery phrase. Only the child phrase goes to BlueWallet. Your parent can recreate every child; keep the parent backup safe.",
  );
  node(
    "p",
    "BlueWallet qualified profile: mainnet without child passphrase. Testnet or a child passphrase uses a generic BIP39 profile and requires separate compatibility verification.",
  );
  node(
    "p",
    "BlueWallet · English · 12 words · Native SegWit account 0. No balance lookup or spending. Indices used in another app cannot be discovered offline. Restore metadata before creating more children.",
  );
  const error = node("p");
  error.role = "alert";
  let store,
    doc,
    verified = false;
  const secret = node("div");
  secret.setAttribute("aria-live", "polite");
  const clear = () => {
    secret.replaceChildren();
    pass.value = "";
  };
  try {
    store = new DerivedWalletStore(wallet);
    doc = store.load();
  } catch (e) {
    error.textContent = `Creation blocked: ${e.message}`;
    return () => {};
  }
  const destination = input("Recovery destination"); destination.value = "BlueWallet";
  const destinationVersion = input("Recovery destination version");
  node("p", "Record the app and version actually used. This does not certify untested profiles or consumers.");
  const name = input("Wallet name");
  button("Travel wallet", () => { name.value = "Travel"; });
  node("p", 'Create and rehearse this derived wallet in the offline parent environment. Import only the child into the travel phone; never transfer the parent there. If the parent was already on that phone, clearing the session cannot prove that no copies remain. In the child wallet, export public account descriptors to Watch-only / Travel. Fund only the intended budget; it is not a key-enforced limit. On return, review balance and pending invoices before archiving.');
  const network = input("Use testnet", "checkbox");
  const pass = input(
    "Child passphrase (optional, independent from parent)",
    "password",
  );
  const review = node("div");
  review.hidden = true;
  node(
    "p",
    "Keep the recovery card and parent backup. A child passphrase must be backed up separately; it is not inherited from the parent. Reservation is permanent even if you cancel.",
    review,
  );
  const list = node("div");
  const detail = node("div");
  function show(r) {
    verified = false;
    clear();
    detail.replaceChildren();
    node("h2", r.name, detail);
    node(
      "p",
      `${childPath(r.index)} · ${r.testnet ? "Testnet" : "Mainnet"}`,
      detail,
    );
    const card = node("details", null, detail);
    node("summary", "Recovery card", card);
    node("pre", recoveryCard(wallet, r), card).className = "recovery-card";
    button(
      "Download recovery card",
      () =>
        download(recoveryCard(wallet, r), "derived-recovery.txt", "text/plain"),
      card,
    );
    node(
      "p",
      r.childPassphraseRequired
        ? "Enter the original child passphrase below before recreating."
        : "This child uses no child passphrase.",
      detail,
    );
    const childPass = input("Original child passphrase", "password", detail);
    button(
      "Reveal child phrase",
      () => {
        secret.replaceChildren();
        try {
          if (r.rootPassphraseRequired !== !!wallet.usesPassphrase)
            throw new Error(
              "Parent passphrase flag does not match this session.",
            );
          const child = recreateChild(wallet, r, childPass.value);
          childPass.value = "";
          if (
            child.childFingerprint !== r.childFingerprint ||
            child.references.join() !== r.references.join()
          )
            throw new Error("Child passphrase or metadata does not match.");
          verified = true;
          node(
            "p",
            "Secret child recovery words — import only these into BlueWallet.",
            secret,
          );
          node("p", child.mnemonic, secret);
          button(
            "Show child phrase QR",
            () => showQR(child.mnemonic, "Secret child phrase"),
            secret,
          );
          button("Hide child phrase", clear, secret);
        } catch (e) {
          error.textContent = e.message;
        }
      },
      detail,
    );
    detail.append(secret);
    node("h3", "Rehearse in BlueWallet", detail);
    node(
      "p",
      "Add wallet → Import wallet → enter child words. Enable BIP39 passphrase only if the child requires it. Confirm Native SegWit and BIP84 account 0. Open wallet details → Show addresses → Receive. Compare indices 0, 1 and 2 below. Then end this session, reopen the same parent and recreate this saved child. A match checks references, not spending or a full backup.",
      detail,
    );
    const candidates = [0, 1, 2].map((i) =>
      input(`BlueWallet receive address ${i}`, "text", detail),
    );
    const status = node("p", null, detail);
    status.role = "status";
    destination.oninput = destinationVersion.oninput = () => { status.textContent = ""; };
    candidates.forEach(
      (e) =>
        (e.oninput = () => {
          status.textContent = "";
        }),
    );
    button(
      "Compare three addresses",
      () => {
        status.textContent = !destination.value.trim() || !destinationVersion.value.trim()
          ? "Enter the recovery destination and version used in this rehearsal."
          : !verified
          ? "Recreate and verify this child before comparing."
          : compareReferences(
                r,
                candidates.map((e) => e.value),
              )
            ? `References checked in this session (${new Date().toISOString()}) · ${destination.value.trim().slice(0,120)} ${destinationVersion.value.trim().slice(0,120)}. Record this result with the recovery card.`
            : "Does not match. Check parent, child passphrase, index, network and path.";
      },
      detail,
    );
    button("Export rehearsal result", () => {
      if(!status.textContent.startsWith("References checked")) { error.textContent="Compare references for this destination and version first."; return; }
      download(JSON.stringify({format:"walletmanager-rehearsal",version:1,destination:destination.value.trim().slice(0,120),consumerVersion:destinationVersion.value.trim().slice(0,120),index:r.index,network:r.testnet?"testnet":"mainnet",references:r.references,checkedAt:new Date().toISOString(),notice:"Local address comparison; not proof of spending or complete recovery."},null,2),"walletmanager-rehearsal.json","application/json");
    }, detail);
  }
  function refresh() {
    list.replaceChildren();
    for (const r of doc.records)
      button(`Recreate · ${r.name} · #${r.index}`, () => show(r), list);
  }
  const reviewButton = button("Review recovery", () => {
    error.textContent = "";
    review.hidden = false;
  });
  review.before(reviewButton);
  let busy = false;
  button(
    "Reserve derived wallet",
    async () => {
      if (busy) return;
      busy = true;
      try {
        doc = await store.reserve(name.value, !!network.selected, pass.value);
        if (!isCurrent()) return;
        review.hidden = true;
        name.value = "";
        pass.value = "";
        refresh();
        show(doc.records.at(-1));
      } catch (e) {
        if (isCurrent()) error.textContent = e.message;
      } finally {
        busy = false;
      }
    },
    review,
  );
  button(
    "Cancel",
    () => {
      review.hidden = true;
      pass.value = "";
    },
    review,
  );
  button("Export derived wallet metadata", () =>
    download(
      JSON.stringify(store.load()),
      "derived-wallets.json",
      "application/json",
    ),
  );
  const file = input("Restore derived wallet metadata", "file");
  file.accept = ".json,application/json";
  file.onchange = async () => {
    try {
      const f = file.files[0];
      if (!f) return;
      if (f.size > 1_000_000) throw new Error("Metadata too large.");
      doc = await store.import(await f.text());
      if (isCurrent()) {
        clear();
        detail.replaceChildren();
        refresh();
        error.textContent =
          "Reservations restored. Repeat the external comparison in this session.";
      }
    } catch (e) {
      if (isCurrent()) error.textContent = e.message;
    } finally {
      file.value = "";
    }
  };
  const hide = () => {
    if (document.hidden) {
      clear();
      detail
        .querySelectorAll("input[type=password]")
        .forEach((e) => (e.value = ""));
    }
  };
  document.addEventListener("visibilitychange", hide); // DOM is discarded on navigation; no secret is retained in metadata.
  refresh();
  return () => {
    document.removeEventListener("visibilitychange", hide);
    clear();
    detail.replaceChildren();
  };
}
function download(text, name, type) {
  const url = URL.createObjectURL(new Blob([text], { type }));
  const a = document.createElement("a");
  a.href = url;
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
