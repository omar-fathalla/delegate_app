// TAS-679: the leave attachment path names the chain (storage.rules proves a
// company outside trimmed claims by that chain's delegate doc). Old data
// without an organizationUID keeps the old path.
import 'package:delegate_app/features/hr/data/leave_attachment_path.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('path under the chain and company', () {
    expect(
      leaveAttachmentStoragePath(
        organizationUID: 'seed-fake-tas679-org',
        companyUID: 'seed-fake-tas679-co',
        uid: 'seed-fake-tas679-del',
        fileName: '1_a.pdf',
      ),
      'organizations/seed-fake-tas679-org/companies/seed-fake-tas679-co/'
      'leave_attachments/seed-fake-tas679-del/1_a.pdf',
    );
  });

  test('empty or blank organizationUID falls back to the old path', () {
    for (final org in ['', '  ']) {
      expect(
        leaveAttachmentStoragePath(
          organizationUID: org,
          companyUID: 'co',
          uid: 'u',
          fileName: 'f.jpg',
        ),
        'leave_attachments/co/u/f.jpg',
      );
    }
  });

  test('TAS-1019: empty or blank companyUID is refused before any upload', () {
    for (final org in ['seed-fake-tas679-org', '']) {
      for (final co in ['', '  ']) {
        expect(
          () => leaveAttachmentStoragePath(
            organizationUID: org,
            companyUID: co,
            uid: 'u',
            fileName: 'f.jpg',
          ),
          throwsArgumentError,
        );
      }
    }
  });

  test('TAS-1019: empty uid is refused too', () {
    expect(
      () => leaveAttachmentStoragePath(
        organizationUID: 'o',
        companyUID: 'c',
        uid: ' ',
        fileName: 'f.jpg',
      ),
      throwsArgumentError,
    );
  });

  test('content type follows the extension', () {
    expect(leaveAttachmentContentType('1_scan.PDF'), 'application/pdf');
    expect(leaveAttachmentContentType('1_a.jpg'), 'image/jpeg');
    expect(leaveAttachmentContentType('1_a.jpeg'), 'image/jpeg');
    expect(leaveAttachmentContentType('1_a.png'), 'image/png');
    expect(leaveAttachmentContentType('1_a.heic'), 'image/heic');
    expect(leaveAttachmentContentType('1_noext'), 'application/octet-stream');
    expect(leaveAttachmentContentType('1_a.docx'), 'application/octet-stream');
  });
}
