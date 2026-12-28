import 'package:flutter/material.dart';

import 'orders.dart' show heading;
import 'theme.dart';

/// A short how-to that staff can open from More.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  static const sections = <(String, String)>[
    (
      'Start of the day',
      'Open the app from your Home Screen. In More, check that notifications are on. Look at Home for orders under "Needs attention" and "Today".'
    ),
    (
      'A new party tray order',
      'It shows TO CONFIRM. Check the date, items and address. If there is no date, set it first. Tap "Confirm order" and enter the delivery fee (0 for pickup). The customer is messaged. If the message is not sent, tell the owner.'
    ),
    (
      'Changed orders',
      'An order marked CHANGED: CONFIRM AGAIN is confirmed by the owner only.'
    ),
    (
      'Preparing and finishing',
      'Tap "Preparing", then "Ready", then "Order done" when it has been handed over.'
    ),
    (
      'Contacting the customer',
      'Open the order and tap the phone to call, or the map to see the address.'
    ),
    (
      'Lunch menu',
      'In Menu, tick the dishes available today, check the prices, then confirm.'
    ),
    (
      'Messages on the Facebook Page',
      'A customer who types an order without filling out the form is asked to fill it out. It is not in the app until they do, so check the Page inbox often.'
    ),
    (
      'Keep it safe',
      'Do not share your password. If your phone is lost, tell the owner right away.'
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Staff guide')),
        body: centered(ListView(padding: const EdgeInsets.all(14), children: [
          for (final (title, text) in sections) ...[
            heading(title),
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(text))),
          ],
        ])),
      );
}
