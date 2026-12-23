import 'scanner_result_native_test.dart' as retry;
import 'visual_review_native_test.dart' as visual;
import 'scan_editor_corrections_native_test.dart' as corrections;
import 'app_walkthrough_test.dart' as walkthrough;

void main() {
  retry.main();
  visual.runVisual(true);
  corrections.main();
  walkthrough.main();
}
