#!/bin/bash
# The Windows side of "A guide to the adjusted branch (unlocked)".
# Every command shown in the post's Windows columns, in order, in Git Bash.
# Lines marked "# setup" are not shown in the post but needed to run through.
# It works in a fresh temporary directory and leaves it behind for you to inspect.
set -eu
cd "$(mktemp -d)"


# --- 00-locked
# create detects a crippled filesystem and checks out the adjusted branch by itself
datalad create repo && cd repo
echo "content" > file.bin
datalad save -m "add file"
# a regular, writable file with the content
ls -l file.bin
# git records a regular file (mode 100644)
git ls-tree HEAD file.bin
# unlock has nothing to do, no "unlock(ok)"
datalad unlock file.bin
ls -l file.bin
# nothing changed
git status
echo "new content" > file.bin
datalad save -m "edit file"
# still a regular file, now with the new content
ls -l file.bin

# --- 01-refs
# HEAD is the "git-annex adjusted branch" commit: it turns the symlink into a regular file; your last commit is below it
git log --oneline --decorate --summary -3
# adjusted branch checked out, master next to it
git branch

# --- 02-two-shapes
# leave the adjusted branch, switch to master
git switch master
# no symlink to follow, only a regular file that contains the literal path
cat file.bin
# a regular file of 118 bytes (the path), not 12 (the content)
ls -l file.bin
# git records 120000 (symlink), not 100644 (regular file)!
git ls-tree HEAD file.bin
# back to the adjusted branch: the content is there again
git switch "adjusted/master(unlocked)"
cat file.bin

# --- 03-filter
# every path goes through the annex filter
git check-attr filter -- file.bin
cat .git/info/attributes
git config --get-regexp '^filter\.annex'
# post-checkout and post-merge run "git annex smudge --update"
ls .git/hooks | grep -v sample
# git stores a pointer, git-annex put the content on disk
git cat-file -p :file.bin
cat file.bin

# --- 04-save
# master and basis on your last commit, the adjusted branch one adjusting commit above
git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/

# --- 05-reset-view
echo "data" > data.bin
datalad save -m "add data"
# always unlocked
echo "junk" > data.bin
datalad save -m "overwrite with junk"
# drop the last commit with HEAD~1?
git reset --hard HEAD~1
# nope! HEAD~1 is master's copy of the junk commit, only the adjusting commit is gone
# drop one more?
git reset --hard HEAD~1
# still not data: the path to data's object, master's symlink form
cat data.bin
# master and basis still on the junk commit, the adjusted branch below them
git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master

# --- 09-reset-below-basis
# keep working
echo "precious" > precious.bin
datalad save -m "add precious data"
# a new adjusting commit on top of master, junk included; "add precious data" is not in master ...
git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
# ... and "add precious data" is on no branch at all
git log --all --oneline --no-decorate --grep "add precious data"
# precious.bin sits inside the adjusting commit instead, and so does data.bin's way back to data
git log -1 --stat --oneline --no-decorate
# precious.bin is still on disk, for now
ls

# --- 13-update-loss
git clone -q --bare . ../sibling.git  # setup
git remote add sibling ../sibling.git  # setup
datalad clone ../sibling.git ../theirs  # setup
echo "theirs" > ../theirs/theirs.bin  # setup
datalad -C ../theirs save -m "add theirs"  # setup
datalad -C ../theirs push --to origin  # setup
datalad update --how=merge -s sibling
# the collaborator's commit on top of the junk, a new adjusting commit on top; no precious data anywhere
git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
# precious.bin is gone: the adjusted branch was rebuilt from basis
ls
# and the junk is back: master never dropped it
cat data.bin

# --- 06-reset-pointer
echo "content" > notes.bin
datalad save -m "add notes"
echo "edited" > notes.bin
git reset --hard
# git calls the work tree clean ...
git status
# ... but the file holds the pointer, not the content: no hook ran after the reset
cat notes.bin
# post-checkout runs "git annex smudge --update"
git checkout -- .
# the content is back
cat notes.bin

# --- 10-reset-corresponding
# leave the adjusted branch
git checkout master
# reset the real history to before the junk
git reset --hard ':/add data'
# rebuild the adjusted branch from the reset master
git annex adjust --unlock --force
git branch
# master and basis are reset, the adjusted branch sits on top of them
git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -3
# precious.bin does not come back: it never reached master
ls
# but junk is gone!
cat data.bin

# --- 15-puzzle
cd .. && datalad create puzzle && cd puzzle
git init -q --bare ../puzzle-sibling.git
datalad siblings add -s sibling --url ../puzzle-sibling.git
datalad push --to sibling
datalad clone ../puzzle-sibling.git ../collaborator
# by accident on master
git checkout master
echo "first" > saved-on-master.bin
datalad save -m "save on master"
# back to the adjusted branch
git checkout "adjusted/master(unlocked)"
echo "second" > saved-on-adjusted.bin
datalad save -m "save on the adjusted branch"
datalad push --to sibling

# --- 16-puzzle-update
# your collaborator adds a file and pushes it
datalad -C ../collaborator update --how=merge
echo "third" > ../collaborator/saved-on-sibling.bin
datalad -C ../collaborator save -m "save on sibling"
datalad -C ../collaborator push --to origin
# you update
datalad update --how=merge -s sibling

