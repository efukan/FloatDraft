# Sourced by the release scripts. Reads TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH from
# ~/.config/floatdraft/release.env (or $FLOATDRAFT_RELEASE_ENV). The file is parsed, not executed, and values
# already in the environment win. Template: scripts/release.env.example.
load_release_env() {
    local file="${FLOATDRAFT_RELEASE_ENV:-$HOME/.config/floatdraft/release.env}"
    [[ -f "$file" ]] || return 0
    local line key value
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "$line" || "$line" == \#* ]] && continue
        line="${line#export }"
        [[ "$line" == *=* ]] || continue
        key="${line%%=*}"
        value="${line#*=}"
        value="${value%\"}"; value="${value#\"}"; value="${value%\'}"; value="${value#\'}"
        value="${value/#\~/$HOME}"
        case "$key" in
            TEAM_ID|ASC_KEY_ID|ASC_ISSUER_ID|ASC_KEY_PATH)
                if [[ -z "${!key:-}" ]]; then
                    printf -v "$key" '%s' "$value"
                    export "${key?}"
                fi
                ;;
        esac
    done <"$file"
}

# The version and build number in project.yml.
read_project_version() {
    VERSION="$(awk '/MARKETING_VERSION:/ { print $2; exit }' project.yml)"
    BUILD="$(awk '/CURRENT_PROJECT_VERSION:/ { print $2; exit }' project.yml)"
    [[ -n "$VERSION" && -n "$BUILD" ]] || { echo "could not read the version and build number from project.yml"; exit 1; }
}

has_asc_key() { [[ -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; }
