// Serves the site at env.ORIGIN under the hostname this Worker is attached to. www redirects to the apex.
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.hostname.startsWith("www.")) {
      url.protocol = "https:";
      url.hostname = url.hostname.slice("www.".length);
      return Response.redirect(url.toString(), 301);
    }
    const visitorHost = url.hostname;
    url.protocol = "https:";
    url.hostname = env.ORIGIN;

    const response = await fetch(new Request(url, request), { redirect: "manual" });

    // Keep the origin's own redirects (e.g. a missing trailing slash) on the visitor's hostname.
    const location = response.headers.get("location");
    if (!location) return response;
    const target = new URL(location, url);
    if (target.hostname !== env.ORIGIN) return response;
    target.hostname = visitorHost;
    const headers = new Headers(response.headers);
    headers.set("location", target.toString());
    return new Response(response.body, { status: response.status, headers });
  },
};
