import 'package:flutter/foundation.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The most header text scales: the row's height is fixed, and body and CTA
/// keep the user's own scale.
@internal
const double kBubblesMaxHeaderTextScale = 1.5;

/// Material's strings, or null in an app without its delegates (a
/// `CupertinoApp`), where callers fall back to English.
@internal
MaterialLocalizations? bubblesLocalizations(BuildContext context) =>
    Localizations.of<MaterialLocalizations>(context, MaterialLocalizations);

/// The platform's "Reduce Motion". iOS reports it only on the dispatcher;
/// Android's "remove animations" arrives as [MediaQueryData.disableAnimations].
@internal
bool bubblesReduceMotion({required bool disableAnimations}) =>
    disableAnimations || WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.reduceMotion;
