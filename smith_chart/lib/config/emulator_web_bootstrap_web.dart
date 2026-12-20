import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

/// Matches `firebase_core_web`'s locked JS SDK version in `pubspec.lock`.
const String _firebaseJsSdkVersion = '11.9.1';

/// Preloads the Firebase JS modules on Web in emulator mode and wraps
/// `window.firebase_auth.initializeAuth` so `connectAuthEmulator` runs
/// synchronously before `onWaitInitState()` attempts any remote token lookup.
Future<void> preconfigureWebAuthEmulator(String host, int port) async {
  if (!kIsWeb) return;
  if (globalContext.getProperty('firebase_core'.toJS) != null) return;

  final origin = 'http://$host:$port';
  final completer = Completer<void>();

  globalContext.setProperty(
    'ff_smith_emu_done'.toJS,
    (() {
      if (!completer.isCompleted) completer.complete();
    }).toJS,
  );
  globalContext.setProperty(
    'ff_smith_emu_err'.toJS,
    ((JSAny err) {
      if (!completer.isCompleted) completer.completeError(err.toString());
    }).toJS,
  );

  final code = '''
(async () => {
  try {
    const [coreMod, authMod, fsMod, fnMod] = await Promise.all([
      import("https://www.gstatic.com/firebasejs/$_firebaseJsSdkVersion/firebase-app.js"),
      import("https://www.gstatic.com/firebasejs/$_firebaseJsSdkVersion/firebase-auth.js"),
      import("https://www.gstatic.com/firebasejs/$_firebaseJsSdkVersion/firebase-firestore.js"),
      import("https://www.gstatic.com/firebasejs/$_firebaseJsSdkVersion/firebase-functions.js"),
    ]);
    window.firebase_core = coreMod;
    window.firebase_firestore = fsMod;
    window.firebase_functions = fnMod;
    window.firebase_auth = Object.assign({}, authMod, {
      initializeAuth: (app, options) => {
        const auth = authMod.initializeAuth(app, options);
        try {
          authMod.connectAuthEmulator(auth, "$origin", { disableWarnings: true });
        } catch (_) {}
        return auth;
      },
    });
    if (window.ff_smith_emu_done) window.ff_smith_emu_done();
  } catch (e) {
    if (window.ff_smith_emu_err) window.ff_smith_emu_err(String(e));
  } finally {
    delete window.ff_smith_emu_done;
    delete window.ff_smith_emu_err;
  }
})();
''';

  final doc = globalContext.getProperty('document'.toJS) as JSObject;
  final script = doc.callMethod<JSObject>('createElement'.toJS, 'script'.toJS);
  script.setProperty('type'.toJS, 'module'.toJS);

  final tt = globalContext.getProperty('trustedTypes'.toJS);
  if (tt != null && tt.isA<JSObject>()) {
    try {
      final policySpec = JSObject();
      policySpec.setProperty('createScript'.toJS, ((JSString s) => s).toJS);
      final policy = (tt as JSObject).callMethod<JSObject>(
        'createPolicy'.toJS,
        'smith-chart-emulator-bootstrap'.toJS,
        policySpec,
      );
      final trusted = policy.callMethod<JSAny>('createScript'.toJS, code.toJS);
      script.setProperty('text'.toJS, trusted);
    } catch (_) {
      script.setProperty('text'.toJS, code.toJS);
    }
  } else {
    script.setProperty('text'.toJS, code.toJS);
  }

  final head = doc.getProperty('head'.toJS) as JSObject?;
  head?.callMethod('appendChild'.toJS, script);
  await completer.future;
}
