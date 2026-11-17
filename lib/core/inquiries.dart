import 'package:flutter/foundation.dart';

import '../models.dart';

/// Quote requests sent from this app (the owner, 2026-11-17: "after ordering a product it has to update and show in
/// the user's mobile"). The request just sent, in the list's own shape (/api/account/inquiries/): every screen that
/// lists or counts them shows it at once, then reads the list again from the website.
class SentInquiries {
  SentInquiries._();

  /// The last one sent (null until one is).
  static final last = ValueNotifier<InquiryRow?>(null);
}
