/// Per-uploader proof-of-work photos on a task (Phase 4).
class TaskProof {
  const TaskProof({
    required this.uploaderUid,
    required this.imagePaths,
    this.uploadedByName = '',
    this.companyUID = '',
    this.organizationId = '',
  });

  final String uploaderUid;
  final List<String> imagePaths;
  final String uploadedByName;
  final String companyUID;

  /// TAS-1194: the chain the proof was sent in (its photos open from there).
  final String organizationId;

  bool get isEmpty => imagePaths.isEmpty;
}
