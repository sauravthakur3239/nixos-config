# User definition for `gorilla` (Saurav).
# Preserves the existing mutable password in /etc/shadow while declaring
# groups and subordinate UID/GID ranges (required for rootless Podman & Distrobox).
{ ... }:
{
  users.users.gorilla = {
    isNormalUser = true;
    description = "Saurav";
    extraGroups = [
      "wheel"
    ];
    autoSubUidGidRange = true;
  };

  # Declarative Git identity.
  # To enable SSH commit signing once your key is added to Bitwarden, uncomment
  # `sshPublicKey` and set `signCommits = true`.
  my.userGit.gorilla = {
    userName = "Saurav";
    userEmail = "t.saurav3239@gmail.com";
    signingFormat = "ssh";
    signCommits = false;
    # sshPublicKey = "ssh-ed25519 AAAA... t.saurav3239@gmail.com";
  };
}
