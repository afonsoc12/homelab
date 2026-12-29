"use strict";

(() => {
    // Native stages render into open shadow roots. Observe each root so helper
    // copy also survives Lit re-renders; never copy or store challenge secrets.
    const observed = new WeakSet();
    const emailMessage = 'Open your email and click "Confirm Account" to continue. Check your spam or junk folder if the email is missing. This page will wait until you open the link.';

    function updateCopy(root) {
        if (root.host?.localName === "ak-stage-email") {
            const paragraph = root.querySelector(".pf-c-form__group > p");
            if (paragraph && paragraph.textContent !== emailMessage) paragraph.textContent = emailMessage;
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
    for (const name of ["ak-flow-executor", "ak-stage-email"]) {
        customElements.whenDefined(name).then(() => requestAnimationFrame(() => observe(document)));
    }
})();
