import 'camera_native_suite.dart' show cameraTest;
import 'keyboard_native_test.dart' as keyboard;
import 'app_walkthrough_test.dart' as walkthrough;

void main() {
  cameraTest();
  keyboard.main();
  walkthrough.main();
}
