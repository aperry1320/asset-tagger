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

(function () {
  // "Watch the Video" links: scroll to the video under the hero and start it (with sound; if the browser blocks that, the visitor taps play).
  function init() {
  var links = document.querySelectorAll('a[href="#video"]');
  for (var i = 0; i < links.length; i++) links[i].addEventListener('click', function (e) {
    var sec = document.getElementById('video'), v = sec && sec.querySelector('video');
    if (!sec || !v) return;
    e.preventDefault();
    var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    sec.scrollIntoView({behavior: reduce ? 'auto' : 'smooth', block: 'start'});
    if (history.replaceState) history.replaceState(null, '', '#video');
    var p = v.play();
    if (p && p.then) p.then(function () { v.focus({preventScroll: true}); }, function () { /* autoplay blocked: controls are visible */ });
  });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
