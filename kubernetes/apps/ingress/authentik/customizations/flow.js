"use strict";

(() => {
    // Native stages render into open shadow roots. Observe each root so helper
    // copy also survives Lit re-renders; never copy or store challenge secrets.
    const observed = new WeakSet();
    const emailMessage = 'Open your email and click "Confirm Account" to continue. Check your spam or junk folder if the email is missing. This page will wait until you open the link.';
    const duoMessage = 'Open Duo Mobile, choose Add, then scan this QR code. On the same phone, tap "Duo activation" instead. After activation, click "Check status". Other authenticator apps cannot scan this Duo activation code.';

    function updateCopy(root) {
        if (root.host?.localName === "ak-stage-email") {
            const paragraph = root.querySelector(".pf-c-form__group > p");
            if (paragraph && paragraph.textContent !== emailMessage) paragraph.textContent = emailMessage;
        }
        if (root.host?.localName === "ak-stage-authenticator-duo") {
            const form = root.querySelector("form");
            if (form && !form.querySelector("[data-homelab-duo-help]")) {
                const help = document.createElement("p");
                help.dataset.homelabDuoHelp = "";
                help.textContent = duoMessage;
                form.prepend(help);
            }
            const activation = root.querySelector("a[href^='duo:']");
            if (activation && activation.textContent !== "Open Duo Mobile on this phone") {
                activation.textContent = "Open Duo Mobile on this phone";
            }
        }
    }

    function observe(root) {
        if (!observed.has(root)) {
            observed.add(root);
            new MutationObserver(() => observe(root)).observe(root, { childList: true, subtree: true });
        }
        updateCopy(root);
        for (const element of root.querySelectorAll("*")) {
            if (element.shadowRoot) observe(element.shadowRoot);
        }
    }

    observe(document);
    for (const name of ["ak-flow-executor", "ak-stage-email", "ak-stage-authenticator-duo"]) {
        customElements.whenDefined(name).then(() => requestAnimationFrame(() => observe(document)));
    }
})();
