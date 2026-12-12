import 'dart:convert';
import 'dart:js_interop';

@JS('window.addEventListener')
external void _addEventListener(JSString type, JSFunction listener);

@JS()
extension type _StorageEvent(JSObject _) implements JSObject {
  external JSString? get key;
  external JSString? get newValue;
}

void watchAppearanceStorage(
  String preferenceKey,
  void Function(Object?) onChanged,
) {
  final storageKey = 'flutter.$preferenceKey';
  _addEventListener(
    'storage'.toJS,
    ((_StorageEvent event) {
      final key = event.key?.toDart;
      if (key != null && key != storageKey) return;
      final value = event.newValue?.toDart;
      try {
        onChanged(value == null ? null : jsonDecode(value));
      } on FormatException {
        onChanged(null);
      }
    }).toJS,
  );
}
