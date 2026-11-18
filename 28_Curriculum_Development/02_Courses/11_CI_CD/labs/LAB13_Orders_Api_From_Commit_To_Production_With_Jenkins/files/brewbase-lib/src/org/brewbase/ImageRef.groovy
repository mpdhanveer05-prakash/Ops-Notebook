package org.brewbase

/** A container image pinned by digest: registry/repository@sha256:... */
class ImageRef implements Serializable {
  String registry
  String repository
  String digest

  String pinned() { "${registry}/${repository}@${digest}" }

  /** Parse an entry of 'docker inspect --format {{index .RepoDigests 0}}'. */
  static ImageRef fromRepoDigest(String repoDigest) {
    String[] parts = repoDigest.trim().split('@')
    if (parts.length != 2 || !parts[1].startsWith('sha256:')) {
      throw new IllegalArgumentException("Not a digest reference: ${repoDigest}")
    }
    int slash = parts[0].indexOf('/')
    if (slash < 1) {
      throw new IllegalArgumentException("No registry host in: ${repoDigest}")
    }
    return new ImageRef(registry: parts[0].substring(0, slash), repository: parts[0].substring(slash + 1), digest: parts[1])
  }
}
