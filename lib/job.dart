import 'package:flutter/material.dart';
import 'main.dart';
import 'receipt.dart';

typedef Row_ = Map<String, dynamic>;

/// Set when "Return to home" is pressed, so the Home tab is shown.
final goHome = ValueNotifier<int>(0);

enum JobState {
  completed('Completed', Color(0xFF16A34A)),
  inProgress('In Progress', Color(0xFF8C5CCC)),
  pending('Pending', Color(0xFFD97706)),
  failed('Failed', Color(0xFFDC2626)),
  cancelled('Cancelled', Color(0xFF6B6B6F));

  const JobState(this.label, this.color);
  final String label;
  final Color color;
}

JobState stateOf(Row_ j) {
  final stage = j['rider_stage'], status = j['status'];
  if (stage == 'completed' || status == 'delivered') return JobState.completed;
  if (status == 'cancelled') return JobState.cancelled;
  if (stage == 'failed') return JobState.failed;
  return stage == null ? JobState.pending : JobState.inProgress;
}

/// When it was delivered, or else when it was made.
DateTime dateOf(Row_ j) =>
    DateTime.parse((j['delivered_at'] ?? j['created_at']) as String).toLocal();

/// Replaces the current screen, or adds to it, with the receipt for [j].
Future<void> openReceipt(BuildContext context, Row_ j, {bool replace = false}) async {
  final navigator = Navigator.of(context);
  var rider = 'KIVO rider';
  try {
    final me = await db
        .from('rider_profiles')
        .select('name')
        .eq('id', db.auth.currentUser!.id)
        .single();
    rider = me['name'] as String;
  } catch (_) {
    // The receipt is still useful without the name.
  }
  final route = MaterialPageRoute<void>(
    builder: (_) => ReceiptScreen(
      Receipt(
        code: '${j['code']}',
        deliveredAt: j['delivered_at'] == null
            ? null
            : DateTime.parse(j['delivered_at'] as String).toLocal(),
        business: '${j['business_name']}',
        rider: rider,
        customer: '${j['recipient_name'] ?? 'Not given'}',
        pickup: '${j['pickup_address']}',
        dropoff: '${j['dropoff_address']}',
        price: naira(j['fee'] as num),
      ),
      onHome: () => goHome.value++,
      // Only a delivery just finished replaces its screen with the receipt.
      celebrate: replace,
    ),
  );
  if (!navigator.mounted) return;
  if (replace) {
    await navigator.pushReplacement(route);
  } else {
    await navigator.push(route);
  }
}
