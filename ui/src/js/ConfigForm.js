// The `forge-config-form` element shows the forms of the configuration of a
// container image. The attributes are:
//
// - `image`: the reference of the image.
// - `component`: the name of the service component.
// - `mode`: `podman` (the default) or `nixos`. In the `nixos` mode, the
//   element shows no links to download the changed files.
// - `environment`: `process.publicEnvironmentSchema` as JSON.
// - `config`: `process.publicConfig` as JSON.
// - `cli`: `{ spec, argv }` as JSON, with `process.usageSpec` and
//   `process.argv`, or `null`. With `cli`, the form of the command line shows
//   the flags of `spec`.
//
// The element loads `js/forms-island.js` when it is in the page for the
// first time. Thus, pages without forms do not load the bundle. After each
// change, the element sends a `forge-command` event. Its `detail` is
// `{ command, nixos }`: a `podman run` command, and the definitions for
// `forge.apps.<name>` of a NixOS configuration.
let bundle;
const loadBundle = () => {
  bundle ??= import(new URL("js/forms-island.js", document.baseURI).href);
  return bundle;
};

customElements.define(
  "forge-config-form",
  class extends HTMLElement {
    static get observedAttributes() {
      return ["image", "component", "mode", "environment", "config", "cli"];
    }

    connectedCallback() {
      this.render();
    }

    attributeChangedCallback() {
      if (this.isConnected) this.render();
    }

    disconnectedCallback() {
      this.unmount?.();
      this.unmount = undefined;
    }

    async render() {
      const inputs = {
        image: this.getAttribute("image") ?? "",
        component: this.getAttribute("component") ?? "",
        mode: this.getAttribute("mode") === "nixos" ? "nixos" : "podman",
        environment: JSON.parse(this.getAttribute("environment") || "{}"),
        config: JSON.parse(this.getAttribute("config") || "{}"),
        cli: JSON.parse(this.getAttribute("cli") || "null"),
      };
      const key = JSON.stringify(inputs);
      if (key === this.key) return;
      this.key = key;
      try {
        const { mount } = await loadBundle();
        if (key !== this.key || !this.isConnected) return;
        this.unmount?.();
        this.unmount = mount(this, inputs);
      } catch (error) {
        console.error("forge-config-form:", error);
      }
    }
  },
);
