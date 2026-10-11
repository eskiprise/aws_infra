// CloudFront Function (runtime cloudfront-js-1.0, so ES5 only) on viewer request for the
// club site — the same code for the dev and prod distributions, loaded with file() from
// ttrpg_club_frontend_dev/main.tf and ttrpg_club_frontend_prod/main.tf.
function handler(event) {
  var request = event.request;
  var host = request.headers.host ? request.headers.host.value : "";
  var uri = request.uri;
  var isMiniApp = uri.indexOf("/telegram") === 0;

  // Pages of the domain's previous owner (a supplement shop), still linked from old spam
  // sites. 410 tells search engines they're gone for good, rather than serving them the
  // club's page under those addresses.
  if (/\.php$/i.test(uri)) {
    return { statusCode: 410, statusDescription: "Gone" };
  }

  // One redirect straight to the canonical address: www -> apex, "/about/" -> "/about".
  // Not for the Mini App: its URL is registered with BotFather exactly as it is. Drops the
  // query string, as the original www redirect did.
  var canonicalHost = host === "www.dnaclub.com.ua" ? "dnaclub.com.ua" : host;
  var canonicalUri = uri;
  if (!isMiniApp && uri.length > 1 && uri.charAt(uri.length - 1) === "/") {
    canonicalUri = uri.replace(/\/+$/, "") || "/";
  }
  if (canonicalHost !== host || canonicalUri !== uri) {
    return {
      statusCode: 301,
      statusDescription: "Moved Permanently",
      headers: { location: { value: "https://" + canonicalHost + canonicalUri } }
    };
  }

  // A page URL (no file extension) is served from its prerendered copy, _pre/<path>.html
  // (ttrpg_website2's frontend/scripts/prerender.mjs writes them at deploy time). Where
  // the build made none, S3 answers 403 and the distribution's custom error response
  // serves the SPA shell, index.html — exactly what every page got before prerendering.
  var lastSegment = uri.substring(uri.lastIndexOf("/") + 1);
  if (!isMiniApp && lastSegment.indexOf(".") === -1) {
    request.uri = uri === "/" ? "/_pre/index.html" : "/_pre" + uri + ".html";
  }
  return request;
}
