/// Push operation - upload objects and refs to remote
library;

import 'dart:io';
import 'dart:convert';
import '../core/repository.dart';
import '../remote/remote_manager.dart';
import '../exceptions/git_exceptions.dart';

/// Push result
class PushResult {
  final bool success;
  final List<String> pushedRefs;
  final String? error;

  const PushResult({
    required this.success,
    required this.pushedRefs,
    this.error,
  });
}

/// Push operation
class PushOperation {
  final GitRepository repo;
  final RemoteManager remoteManager;

  PushOperation(this.repo) : remoteManager = RemoteManager(repo.gitDir);

  /// Push to remote
  Future<PushResult> push(
    String remoteName, {
    Credentials? credentials,
    String? refspec,
    bool force = false,
  }) async {
    // Get remote
    final remote = await remoteManager.getRemote(remoteName);
    if (remote == null) {
      throw GitException('Remote not found: $remoteName');
    }

    // Default refspec: push current branch
    final currentBranch = await repo.getCurrentBranch();
    final pushRefspec = refspec ?? 'refs/heads/$currentBranch:refs/heads/$currentBranch';

    try {
      if (remote.isHttps) {
        return await _pushHttps(
          remote,
          pushRefspec,
          credentials as HttpsCredentials?,
          force,
        );
      } else if (remote.isSsh) {
        return await _pushSsh(
          remote,
          pushRefspec,
          credentials as SshCredentials?,
          force,
        );
      } else {
        throw GitException('Unsupported remote protocol: ${remote.url}');
      }
    } catch (e) {
      return PushResult(
        success: false,
        pushedRefs: [],
        error: e.toString(),
      );
    }
  }

  /// Push using HTTPS
  Future<PushResult> _pushHttps(
    Remote remote,
    String refspec,
    HttpsCredentials? credentials,
    bool force,
  ) async {
    final client = HttpClient();
    
    try {
      // Get current commit
      final commitHash = await repo.refs.resolveHead();
      
      // Build push request
      final pushUrl = '${remote.url}/git-receive-pack';
      final request = await client.postUrl(Uri.parse(pushUrl));
      
      if (credentials != null) {
        request.headers.set('Authorization', credentials.getAuthHeader());
      }
      request.headers.set('Content-Type', 'application/x-git-receive-pack-request');

      // Build pack protocol push
      // Simplified - real implementation would need pack file generation
      final pushData = _buildPushData(refspec, commitHash, force);
      request.write(pushData);

      final response = await request.close();
      
      if (response.statusCode != 200) {
        throw GitException('Failed to push: HTTP ${response.statusCode}');
      }

      return PushResult(
        success: true,
        pushedRefs: [refspec],
      );
    } finally {
      client.close();
    }
  }

  /// Push using SSH
  Future<PushResult> _pushSsh(
    Remote remote,
    String refspec,
    SshCredentials? credentials,
    bool force,
  ) async {
    // SSH push would require ssh client library
    throw UnimplementedError('SSH push not yet fully implemented');
  }

  /// Build push data (simplified)
  String _buildPushData(String refspec, String hash, bool force) {
    // This is a simplified version - real implementation needs pack protocol
    final parts = refspec.split(':');
    final localRef = parts[0];
    final remoteRef = parts.length > 1 ? parts[1] : parts[0];
    
    return '$hash $remoteRef\n';
  }
}
