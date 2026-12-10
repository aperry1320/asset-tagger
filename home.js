/* Asset Tagger homepage: sends anything meant for the app (demo, auth links, scanned label links, installed home-screen app) to /app/ */
(function () {
  function route() {
  var l = location, q = l.search, h = l.hash;
  var auth = /(^|[?&])(demo|local|code|error|error_code|error_description|access_token|refresh_token|token_hash|type)=/;
  var go = auth.test(q) || /^#\//.test(h) || /^#.*(access_token|refresh_token|error_description|error_code|type)=/.test(h);
  var standalone = (window.matchMedia && window.matchMedia('(display-mode: standalone)').matches) || window.navigator.standalone === true;
  if (go || standalone) l.replace('/app/' + q + h);
  }
  route();
  window.addEventListener('hashchange', route);
})();
