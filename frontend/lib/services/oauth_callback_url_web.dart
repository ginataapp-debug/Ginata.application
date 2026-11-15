import 'dart:js_interop';

@JS('window.history.replaceState')
external void _replaceState(JSAny? state, JSString title, JSString url);

void clearOAuthCallbackUrl(Uri uri) {
  _replaceState(null, ''.toJS, uri.toString().toJS);
}
