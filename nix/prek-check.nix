# Run every hook in .pre-commit-config.yaml without network access.
#
# The YAML file stays the only definition of the hooks.  prek usually clones
# each hook repository and builds its tools, which the Nix sandbox does not
# permit.  Thus, give prek a local Git repository in place of each remote one.
# It contains the upstream hook manifest, changed only to use the tools on PATH.
{
  lib,
  runCommand,
  editorconfig-checker,
  gitMinimal,
  prek,
  python3Packages,
  shfmt,
  yamlfmt,
  yq-go,
  # The tree to check.
  src,
  # Source of https://github.com/scop/pre-commit-shfmt.
  pre-commit-shfmt,
}:
let
  # Repository URL, as written in the YAML file, to its source and its tools.
  # The tool versions come from nixpkgs, not from `rev` in the YAML file.
  hookRepos = {
    "https://github.com/pre-commit/pre-commit-hooks" = {
      inherit (python3Packages.pre-commit-hooks) src;
      package = python3Packages.pre-commit-hooks;
    };
    "https://github.com/google/yamlfmt" = {
      inherit (yamlfmt) src;
      package = yamlfmt;
    };
    "https://github.com/scop/pre-commit-shfmt" = {
      src = pre-commit-shfmt;
      package = shfmt;
    };
    "https://github.com/editorconfig-checker/editorconfig-checker" = {
      inherit (editorconfig-checker) src;
      package = editorconfig-checker;
    };
  };
in
runCommand "prek-check"
  {
    nativeBuildInputs = [
      gitMinimal
      prek
      yq-go
    ]
    ++ lib.mapAttrsToList (_: repo: repo.package) hookRepos;
  }
  ''
    export HOME="$TMPDIR/home"
    mkdir "$HOME"
    git config --global user.name nix
    git config --global user.email nix@localhost
    git config --global init.defaultBranch main

    # The store copy is read-only, and some hooks fix files in place.
    cp --recursive ${src} work
    chmod --recursive u+w work
    config="$PWD/work/.pre-commit-config.yaml"

    declare -A manifests=(
      ${lib.concatStringsSep "\n  " (
        lib.mapAttrsToList (
          url: repo: "[${lib.escapeShellArg url}]=${repo.src}/.pre-commit-hooks.yaml"
        ) hookRepos
      )}
    )

    yq '.repos[] | select(.repo == "http*") | .repo + " " + .rev' "$config" > repos
    while read -r url rev; do
      if [[ -z "''${manifests[$url]:-}" ]]; then
        echo "error: $url is in .pre-commit-config.yaml," \
          "but not in hookRepos in nix/prek-check.nix" >&2
        exit 1
      fi
      repo="$PWD/hooks/''${url#https://}"
      git init --quiet "$repo"
      yq '.[] |= (.language = "system" | del(.language_version, .additional_dependencies))' \
        "''${manifests[$url]}" > "$repo/.pre-commit-hooks.yaml"
      git -C "$repo" add --all
      git -C "$repo" commit --quiet --message "$rev"
      git -C "$repo" tag "$rev"
      git config --global "url.file://$repo.insteadOf" "$url"
    done < repos

    cd work
    git init --quiet
    # Some tracked files can match .gitignore.
    git add --all --force
    prek run --all-files --show-diff-on-failure
    touch "$out"
  ''
