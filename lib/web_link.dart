import 'dart:js_interop';

@JS('open')
external JSAny? _open(String url, String target);

void callNumber(String number) =>
    _open('tel:${number.replaceAll(RegExp(r'[^0-9+]'), '')}', '_self');

void openMap(String address) => _open(
    'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}',
    '_blank');
