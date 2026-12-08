import 'package:flutter/material.dart';
import 'settled_bottom_sheet.dart';

/// Shared player option surface; its result waits for the closing animation.
Future<T?> showPlaybackOptionsSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool showCancel = true,
  Color? backgroundColor,
  double? elevation,
  BoxConstraints? constraints,
}) =>
    showSettledBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (MediaQuery.sizeOf(context).height -
                      MediaQuery.viewInsetsOf(context).bottom) *
                  .9,
              maxWidth: constraints?.maxWidth ?? 640,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: SingleChildScrollView(child: builder(context))),
              if (showCancel) ...[
                const Divider(height: 1),
                ListTile(
                  title: const Text('取消', textAlign: TextAlign.center),
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
