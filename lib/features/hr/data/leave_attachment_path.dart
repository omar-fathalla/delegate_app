/// TAS-679: where a delegate's leave attachment is uploaded.
///
/// The path names the chain and the company
/// (`organizations/{org}/companies/{co}/leave_attachments/{uid}/{file}`), so
/// storage.rules can prove a company outside the token's claims with one
/// read of the delegate doc under that chain (the way permission photos do),
/// instead of `delegate_memberships`, which Storage could not read on
/// tashil-dev. A delegate with no `organizationUID` (old data) keeps the old
/// path `leave_attachments/{co}/{uid}/{file}`, so the path never holds an
/// empty segment.
String leaveAttachmentStoragePath({
  required String organizationUID,
  required String companyUID,
  required String uid,
  required String fileName,
}) {
  final org = organizationUID.trim();
  final co = companyUID.trim();
  if (org.isEmpty) return 'leave_attachments/$co/$uid/$fileName';
  return 'organizations/$org/companies/$co/leave_attachments/$uid/$fileName';
}

/// TAS-679: the upload's content type from the file extension (it was always
/// `image/jpeg`, also for a PDF). Unknown extensions are sent as
/// `application/octet-stream`, which storage.rules `uploadOk` accepts.
String leaveAttachmentContentType(String fileName) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    case 'gif':
      return 'image/gif';
    case 'heic':
      return 'image/heic';
    case 'heif':
      return 'image/heif';
    case 'pdf':
      return 'application/pdf';
    default:
      return 'application/octet-stream';
  }
}
