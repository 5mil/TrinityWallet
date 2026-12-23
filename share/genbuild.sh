#!/bin/sh

if [ $# -gt 0 ]; then
    FILE="$1"
    shift
    if [ -f "$FILE" ]; then
        INFO="$(head -n 1 "$FILE")"
    fi
else
    echo "Usage: $0 <filename>"
    exit 1
fi

if [ -e "$(which git)" ] && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    # clean 'dirty' status of touched files that haven't been modified
    git diff >/dev/null 2>/dev/null

    # Prefer an annotated description; fall back to the client version plus
    # the commit, so a repo with no tags still reports a real revision.
    DESC="$(git describe --dirty 2>/dev/null || true)"
    if [ -z "$DESC" ]; then
        SHORT="$(git rev-parse --short=12 HEAD 2>/dev/null || true)"
        if [ -n "$SHORT" ]; then
            MAJ=0; MIN=0; REV=0; BLD=0
            if [ -f clientversion.h ]; then
                MAJ=$(sed -n 's/^#define CLIENT_VERSION_MAJOR[[:space:]]*//p' clientversion.h)
                MIN=$(sed -n 's/^#define CLIENT_VERSION_MINOR[[:space:]]*//p' clientversion.h)
                REV=$(sed -n 's/^#define CLIENT_VERSION_REVISION[[:space:]]*//p' clientversion.h)
                BLD=$(sed -n 's/^#define CLIENT_VERSION_BUILD[[:space:]]*//p' clientversion.h)
            fi
            DIRTY=""
            git diff --quiet 2>/dev/null || DIRTY="-dirty"
            DESC="v${MAJ}.${MIN}.${REV}.${BLD}-g${SHORT}${DIRTY}"
        fi
    fi

    # get a string like "2012-04-10 16:27:19 +0200"
    TIME="$(git log -n 1 --format="%ci" 2>/dev/null || true)"
fi

if [ -n "$DESC" ]; then
    NEWINFO="#define BUILD_DESC \"$DESC\""
else
    NEWINFO="// No build information available"
fi

# only update build.h if necessary
if [ "$INFO" != "$NEWINFO" ]; then
    echo "$NEWINFO" >"$FILE"
    echo "#define BUILD_DATE \"$TIME\"" >>"$FILE"
fi
