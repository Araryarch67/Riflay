import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/app_version.dart';
import 'package:riflay/ui/widgets/whats_new.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('someone updated sees what\'s new once; someone new gets the welcome instead', () async {
    SharedPreferences.setMockInitialValues({'onboarding.completed.v1': true, 'whatsnew.seen': '0.0.1'});
    final updated = await SharedPreferences.getInstance();
    expect(WhatsNew.showFor(updated), isTrue);
    expect(WhatsNew.showFor(updated), isFalse, reason: 'once per version');
    expect(updated.getString('whatsnew.seen'), appVersion);

    SharedPreferences.setMockInitialValues({});
    final fresh = await SharedPreferences.getInstance();
    expect(WhatsNew.showFor(fresh), isFalse);
    expect(WhatsNew.showFor(fresh), isFalse, reason: 'not after the welcome either: this version is theirs already');
  });
}
