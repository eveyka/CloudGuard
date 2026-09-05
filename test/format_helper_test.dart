import 'package:flutter_test/flutter_test.dart';
import 'package:personalcloud/utils/format_helper.dart';

void main() {
  test('FormatHelper formatCompact and formatItemCount test', () {
    expect(FormatHelper.formatCompact(0), '0');
    expect(FormatHelper.formatItemCount(0), '0 items');

    expect(FormatHelper.formatCompact(1), '1');
    expect(FormatHelper.formatItemCount(1), '1 item');

    expect(FormatHelper.formatCompact(500), '500');
    expect(FormatHelper.formatItemCount(500), '500 items');

    expect(FormatHelper.formatCompact(999), '999');
    expect(FormatHelper.formatItemCount(999), '999 items');

    expect(FormatHelper.formatCompact(1000), '1k');
    expect(FormatHelper.formatItemCount(1000), '1k items');

    expect(FormatHelper.formatCompact(1200), '1.2k');
    expect(FormatHelper.formatItemCount(1200), '1.2k items');

    expect(FormatHelper.formatCompact(10000), '10k');
    expect(FormatHelper.formatItemCount(10000), '10k items');

    expect(FormatHelper.formatCompact(150000), '150k');
    expect(FormatHelper.formatItemCount(150000), '150k items');

    expect(FormatHelper.formatCompact(1000000), '1M');
    expect(FormatHelper.formatItemCount(1000000), '1M items');
  });

  test('FormatHelper formatBytes test', () {
    expect(FormatHelper.formatBytes(0), '0 B');
    expect(FormatHelper.formatBytes(512), '512 B');
    expect(FormatHelper.formatBytes(1024), '1.0 KB');
    expect(FormatHelper.formatBytes(1536), '1.5 KB');
    expect(FormatHelper.formatBytes(1048576), '1.0 MB');
    expect(FormatHelper.formatBytes(10485760), '10 MB');
    expect(FormatHelper.formatBytes(1073741824), '1.0 GB');
  });
}
