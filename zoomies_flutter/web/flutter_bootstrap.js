{{flutter_js}}
{{flutter_build_config}}

// No serviceWorkerSettings: Flutter's own worker only unregisters itself, and on this site that would also
// remove sw.js, which delivers push notifications. index.html registers sw.js instead.
_flutter.loader.load();
