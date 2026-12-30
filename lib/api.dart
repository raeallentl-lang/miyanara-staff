import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const apiUrl = String.fromEnvironment('API_URL');
const firebaseKey = String.fromEnvironment('FIREBASE_API_KEY');

class ApiException implements Exception {
  ApiException(this.message, {this.signedOut = false});
  final String message;
  final bool signedOut;
  @override
  String toString() => message;
}

/// Login uses Firebase's REST API; data comes from the Apps Script web app.
class Api {
  static const _key = 'refreshToken';
  static const _cache = 'ordersCache';
  static const _saved = 'saved:';
  String? _idToken;
  DateTime _expires = DateTime.fromMillisecondsSinceEpoch(0);

  Future<bool> hasSession() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key) != null;
  }

  Future<void> signIn(String email, String password) async {
    final res = await http.post(
      Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$firebaseKey'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(
          {'email': email, 'password': password, 'returnSecureToken': true}),
    );
    if (res.statusCode != 200) {
      throw ApiException('Wrong email or password, or too many tries.');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    await _forget();
    await _save(data['idToken'], data['refreshToken'], data['expiresIn']);
  }

  Future<void> signOut() async {
    _idToken = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    await _forget();
  }

  /// Removes everything kept on this phone for the last account.
  Future<void> _forget() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().toList()) {
      if (k == _cache || k.startsWith(_saved)) await prefs.remove(k);
    }
  }

  Future<Map<String, dynamic>> _keep(
      String name, Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_saved$name', jsonEncode(data));
    return data;
  }

  /// The last answer kept under a name, to show while the new one loads.
  Future<Map<String, dynamic>?> saved(String name) async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString('$_saved$name');
    return text == null ? null : jsonDecode(text) as Map<String, dynamic>;
  }

  Future<void> _save(String id, String refresh, String seconds) async {
    _idToken = id;
    _expires =
        DateTime.now().add(Duration(seconds: int.parse(seconds) - 60));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, refresh);
  }

  Future<String> _token() async {
    if (_idToken != null && DateTime.now().isBefore(_expires)) return _idToken!;
    final prefs = await SharedPreferences.getInstance();
    final refresh = prefs.getString(_key);
    if (refresh == null) {
      throw ApiException('Please sign in.', signedOut: true);
    }
    final res = await http.post(
      Uri.parse('https://securetoken.googleapis.com/v1/token?key=$firebaseKey'),
      body: {'grant_type': 'refresh_token', 'refresh_token': refresh},
    );
    if (res.statusCode == 400) {
      await signOut();
      throw ApiException('Please sign in again.', signedOut: true);
    }
    if (res.statusCode != 200) throw ApiException('Could not reach login.');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    await _save(data['id_token'], data['refresh_token'], data['expires_in']);
    return _idToken!;
  }

  Future<Map<String, dynamic>> orders() async {
    final data = await _call({'action': 'orders'});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cache, jsonEncode(data));
    return data;
  }

  /// The last loaded orders, so the app can show something at once.
  Future<Map<String, dynamic>?> cachedOrders() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_cache);
    return saved == null ? null : jsonDecode(saved) as Map<String, dynamic>;
  }

  /// Enough to find the same order again in the sheet.
  static Map<String, dynamic> _ref(Map<String, dynamic> o) => {
        'kind': o['kind'],
        'id': o['id'],
        'row': o['row'],
        'received': o['received'],
        'name': o['name'],
        'items': o['kind'] == 'party' ? o['items'] : null,
      };

  Future<void> setDate(Map<String, dynamic> o, String date, String time) =>
      _call({'action': 'setDate', ..._ref(o), 'date': date, 'time': time});

  Future<void> setStage(Map<String, dynamic> o, String stage) =>
      _call({'action': 'setStage', ..._ref(o), 'stage': stage});

  Future<Map<String, dynamic>> report(String from, String to) =>
      _call({'action': 'report', 'from': from, 'to': to});

  Future<Map<String, dynamic>> ledger(String month) =>
      _call({'action': 'ledger', 'month': month});

  Future<void> saveLedger(
          String id, String date, String type, String item, num amount) =>
      _call({
        'action': 'saveLedger',
        'id': id,
        'date': date,
        'type': type,
        'item': item,
        'amount': amount,
      });

  Future<void> deleteLedger(String id) =>
      _call({'action': 'deleteLedger', 'id': id});

  Future<Map<String, dynamic>> staff(String change, String email) =>
      _call({'action': 'staff', 'change': change, 'email': email});

  /// Firebase emails a link for setting a password.
  Future<void> sendPasswordEmail(String email) async {
    final res = await http.post(
      Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$firebaseKey'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'requestType': 'PASSWORD_RESET', 'email': email}),
    );
    if (res.statusCode != 200) {
      throw ApiException(
          'Could not send. Check that the login exists in Firebase.');
    }
  }

  Future<Map<String, dynamic>> payments(Map<String, dynamic> o) =>
      _call({'action': 'payments', ..._ref(o)});

  Future<Map<String, dynamic>> savePayment(
          Map<String, dynamic> o, Map<String, dynamic> payment) =>
      _call({'action': 'savePayment', ..._ref(o), ...payment});

  Future<Map<String, dynamic>> deletePayment(
          Map<String, dynamic> o, String id) =>
      _call({'action': 'deletePayment', ..._ref(o), 'paymentId': id});

  Future<Map<String, dynamic>> editOrder(
          Map<String, dynamic> o, Map<String, dynamic> changes) =>
      _call({'action': 'editOrder', ..._ref(o), ...changes});

  Future<Map<String, dynamic>> confirmParty(
          Map<String, dynamic> order, num deliveryFee, num downpayment,
          [num? foodTotal]) =>
      _call({
        'action': 'confirmParty',
        'row': order['row'],
        'received': order['received'],
        'name': order['name'],
        'items': order['items'],
        'deliveryFee': deliveryFee,
        'downpayment': downpayment,
        if (foodTotal != null) 'foodTotal': foodTotal,
      });

  Future<Map<String, dynamic>> menu() async =>
      _keep('menu', await _call({'action': 'menu'}));

  Future<Map<String, dynamic>> saveMenu(
          List<Map<String, dynamic>> changes, bool confirm) async =>
      _keep(
          'menu',
          await _call({
            'action': 'saveMenu',
            'changes': changes,
            'confirm': confirm
          }));

  Future<Map<String, dynamic>> saveCashier(String date, num amount) =>
      _call({'action': 'saveCashier', 'date': date, 'amount': amount});

  Future<Map<String, dynamic>> orderOptions() =>
      _call({'action': 'orderOptions'});

  Future<Map<String, dynamic>> saveOrder(Map<String, dynamic> order) =>
      _call({'action': 'saveOrder', ...order});

  Future<void> saveDevice(String token) =>
      _call({'action': 'saveDevice', 'token': token});

  Future<void> removeDevice(String token) =>
      _call({'action': 'removeDevice', 'token': token});

  Future<void> testPush() => _call({'action': 'testPush'});

  Future<Map<String, dynamic>> expenses(String month) async => _keep(
      'expenses:$month',
      await _call({'action': 'expenses', 'month': month}));

  Future<void> saveExpense(String id, String date, String item, num amount) =>
      _call({
        'action': 'saveExpense',
        'id': id,
        'date': date,
        'item': item,
        'amount': amount,
      });

  Future<void> deleteExpense(String id) =>
      _call({'action': 'deleteExpense', 'id': id});

  static const _errors = {
    'BAD_RANGE': 'Pick the dates again.',
    'BAD_LEDGER': 'Enter what it was for, an amount above 0 and a date up to today.',
    'LEDGER_GONE': 'That entry was already deleted.',
    'BAD_EMAIL': 'Enter a staff email that is not the owner email.',
    'BAD_PAYMENT': 'Check the amount, method and date.',
    'PAYMENT_GONE': 'That payment was already deleted. Go back and refresh.',
    'BAD_EXPENSE': 'Enter the item, an amount above 0 and a date up to today.',
    'EXPENSE_GONE': 'That entry was already deleted. Pull down to refresh.',
    'BAD_DATE': 'Pick the date and time again.',
    'BAD_STAGE': 'That change is not allowed.',
    'ALREADY_CLOSED': 'This order is already done or cancelled. Refresh.',
    'NOT_CONFIRMED': 'Confirm the order first.',
    'ASK_OWNER': 'This order has no price saved. Ask the owner to confirm it.',
    'BAD_DEVICE': 'This phone could not be registered.',
    'NO_DEVICE': 'No phone is registered yet. Turn on notifications first.',
    'PUSH_FAILED': 'Firebase refused the notification. Check the Apps Script log.',
    'BAD_ORDER': 'Check the name, schedule, items and quantities.',
    'ORDER_CHANGED': 'This order changed. Go back, refresh and check it again.',
    'ALREADY_CONFIRMED': 'This order was already confirmed.',
    'NOT_PENDING': 'This order is no longer waiting for confirmation.',
    'BAD_AMOUNT': 'Check the amounts. They cannot be more than the total.',
    'OWNER_ONLY': 'Only the owner can do this.',
    'BAD_CASHIER': 'Check the date and amount.',
    'NO_OWNER_SHEET': 'Add OWNER_SHEET_ID in Script Properties first.',
    'BUSY': 'The sheet is busy. Please try again.',
    'NEEDS_TOTAL': 'Enter the food total for this order.',
    'MENU_CHANGED': 'The menu changed in the sheet. Reload and redo.',
    'BAD_PRICE': 'Check the prices.',
    'CLOSED': 'Lunch ordering is closed, so the menu cannot be confirmed now.',
    'NOTHING_TICKED': 'Saved, but not confirmed: tick at least one dish.',
  };

  /// No Content-Type header on purpose: a plain text POST avoids a browser
  /// preflight request, which Apps Script cannot answer.
  Future<Map<String, dynamic>> _call(Map<String, dynamic> request) async {
    final token = await _token();
    final res = await http.post(Uri.parse(apiUrl),
        body: jsonEncode({...request, 'idToken': token}));
    if (res.statusCode != 200) {
      throw ApiException('Server error ${res.statusCode}.');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (data['ok'] == true) return data;
    if (data['error'] == 'NOT_ALLOWED') {
      await signOut();
      throw ApiException('This account is not allowed to use the app.',
          signedOut: true);
    }
    throw ApiException(
        _errors[data['error']] ?? 'Server error: ${data['error']}');
  }
}
