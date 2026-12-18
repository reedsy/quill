#!/bin/bash

set -eo pipefail

PACKAGE=$(node -p "require('./packages/quill/package.json').name")
VERSION=$(node -p "require('./packages/quill/package.json').version")

is_published() {
  local output

  if output=$(npm view "$PACKAGE@$1" version 2>&1)
  then
    return 0
  elif [[ $output == *'code E404'* ]]
  then
    return 1
  else
    echo "$output" >&2
    echo "Could not ask the registry whether $PACKAGE@$1 is published: re-run all jobs to retry." >&2
    exit 1
  fi
}

if is_published "$VERSION"
then
  PUBLISHED_COMMIT=$(npm view "$PACKAGE@$VERSION" gitHead)

  if [ -z "$PUBLISHED_COMMIT" ]
  then
    echo "Version $VERSION is published without a gitHead." >&2
    exit 1
  fi

  git fetch --quiet --depth=1 origin "$PUBLISHED_COMMIT"

  if ! git push origin "$PUBLISHED_COMMIT:refs/tags/$VERSION"
  then
    echo "Could not tag $PUBLISHED_COMMIT, which published $VERSION: if origin's $VERSION tag points elsewhere, delete it, then re-run all jobs." >&2
    exit 1
  fi

  echo "Version $VERSION already published."
  exit 0
fi

npm run build:quill

if is_published ">$VERSION"
then
  COMMIT=$(git rev-parse HEAD)
  BRANCH_TIP=$(git ls-remote --exit-code origin "${GITHUB_REF:?}" | cut -f1)

  if [ "$COMMIT" != "$BRANCH_TIP" ]
  then
    echo "Version $VERSION superseded by a newer published version."
    exit 0
  fi
fi

echo "Publishing version $VERSION"
npm publish packages/quill/dist --tag latest

if ! git push origin "HEAD:refs/tags/$VERSION"
then
  echo "Published $VERSION but could not tag it: re-run all jobs to retry." >&2
  exit 1
fi
