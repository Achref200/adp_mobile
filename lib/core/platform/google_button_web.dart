import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart';

Widget googleButton() => renderButton(configuration: GSIButtonConfiguration(size: GSIButtonSize.large, text: GSIButtonText.continueWith, shape: GSIButtonShape.rectangular, minimumWidth: 320, locale: 'fr'));
