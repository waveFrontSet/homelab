{ pkgs, multiverse, ... }:

let
  # Run a command once per unique parent directory of the staged files passed by pre-commit.
  forEachDir =
    name: cmd:
    pkgs.writeShellScript name ''
      set -euo pipefail
      dirs=$(for f in "$@"; do ${pkgs.coreutils}/bin/dirname "$f"; done | ${pkgs.coreutils}/bin/sort -u)
      for dir in $dirs; do
        ${cmd}
      done
    '';
in
{
  languages.terraform.enable = true;

  packages =
    (with pkgs; [
      age
      fluxcd
      jq
      sops
      tflint
      kubectl-cnpg
    ])
    ++ multiverse.pins {
      # Latest 1.13.x / 1.35.x revisions indexed in nixpkgs-multiverse
      # (nixpkgs moved to 1.14.0 after 1.13.9 and 1.36.0 after 1.35.4).
      talosctl = "1.14.8";
      kubectl = "1.37.4";
    };

  git-hooks.hooks = {
    yamllint = {
      enable = true;
      settings = {
        strict = true;
        configPath = ".yamllint";
      };
    };

    markdownlint-cli2 = {
      enable = true;
      name = "markdownlint-cli2";
      entry = "${pkgs.markdownlint-cli2}/bin/markdownlint-cli2";
      types = [ "markdown" ];
    };

    terraform-format.enable = true;

    terraform-tflint = {
      enable = true;
      name = "tflint";
      entry = "${forEachDir "tflint-dirs" ''${pkgs.tflint}/bin/tflint --chdir="$dir"''}";
      files = "\\.tf$";
    };

    terraform-validate = {
      enable = true;
      name = "terraform validate";
      entry = "${forEachDir "tf-validate-dirs" ''${pkgs.terraform}/bin/terraform -chdir="$dir" validate''}";
      files = "\\.tf$";
    };

    terraform-providers-lock = {
      enable = true;
      name = "terraform providers lock";
      entry = "${forEachDir "tf-lock-dirs" ''${pkgs.terraform}/bin/terraform -chdir="$dir" providers lock -platform=darwin_arm64 -platform=linux_amd64''}";
      files = "(\\.terraform\\.lock\\.hcl|versions\\.tf|providers\\.tf)$";
    };
  };
}
