import 'package:flutter/material.dart';

/// Unlike Navigator's result future, this completes after exit animation too.
Future<T?> showSettledBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  double? elevation,
  Clip? clipBehavior,
  bool isScrollControlled = false,
}) async {
  ModalRoute<dynamic>? route;
  final result = await showModalBottomSheet<T>(
    context: context,
    backgroundColor: backgroundColor,
    elevation: elevation,
    clipBehavior: clipBehavior,
    isScrollControlled: isScrollControlled,
    builder: (context) {
      route = ModalRoute.of(context);
      return builder(context);
    },
  );
  await route?.completed;
  return result;
}
