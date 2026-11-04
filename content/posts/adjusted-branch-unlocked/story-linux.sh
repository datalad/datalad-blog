#!/bin/bash
# The Linux side of "A guide to the adjusted branch (unlocked)".
# Every command shown in the post's Linux columns, in order.
# Lines marked "# setup" are not shown in the post but needed to run through.
# It works in a fresh temporary directory and leaves it behind for you to inspect.
set -eu
cd "$(mktemp -d)"


# --- 00-locked
# create stays on master
datalad create repo && cd repo
echo "content" > file.bin
datalad save -m "add file"
# a symlink into the annex store, where the content is read-only
ls -l file.bin
# git records a symlink (mode 120000)
git ls-tree HEAD file.bin
# unlock replaces the symlink with a writable copy
datalad unlock file.bin
ls -l file.bin
# the symlink -> file switch is staged as a typechange
git status
echo "new content" > file.bin
datalad save -m "edit file"
# save stores the new content as a new read-only object and puts a new symlink in place
ls -l file.bin

# --- 01-refs
# HEAD is your last commit
git log --oneline --decorate --summary -2
# only master
git branch

# --- 02-two-shapes
# already on master, the symlink is followed
cat file.bin

# --- 03-filter
# the filter is set up here too ...
git check-attr filter -- file.bin
cat .git/info/attributes
git config --get-regexp '^filter\.annex'
ls .git/hooks | grep -v sample
# ... but git stores a symlink, so the filter has nothing to do
git cat-file -p :file.bin
cat file.bin

# --- 04-save
# only master: your commits
git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/

# --- 05-reset-view
echo "data" > data.bin
datalad save -m "add data"
# unlock to modify
datalad unlock data.bin
echo "junk" > data.bin
datalad save -m "overwrite with junk"
# drop the junk commit
git reset --hard HEAD~1
# data again
cat data.bin
# the junk commit is gone
git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master

# --- 09-reset-below-basis
# data is back, keep working
echo "precious" > precious.bin
datalad save -m "add precious data"
# "add precious data" on top of "add data"
git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
git log --all --oneline --no-decorate --grep "add precious data"
ls

# --- 13-update-loss
git clone -q --bare . ../sibling.git  # setup
git remote add sibling ../sibling.git  # setup
datalad clone ../sibling.git ../theirs  # setup
echo "theirs" > ../theirs/theirs.bin  # setup
datalad -C ../theirs save -m "add theirs"  # setup
datalad -C ../theirs push --to origin  # setup
datalad update --how=merge -s sibling
git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
# precious.bin is still there, next to theirs.bin
ls
# data, as after the reset
cat data.bin

# --- 06-reset-pointer
echo "content" > notes.bin
datalad save -m "add notes"
datalad unlock notes.bin
echo "edited" > notes.bin
git reset --hard
git status
# the content: git restored the symlink
cat notes.bin
git checkout -- .
cat notes.bin




# --- 14-simulate
# pretend the filesystem is crippled, before the dataset exists
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=annex.crippledfilesystem GIT_CONFIG_VALUE_0=true
cd .. && datalad create sim && cd sim
echo "1" > one.bin
datalad save -m "add one"
echo "2" > two.bin
datalad save -m "add two"
# the correct reset from above ...
git checkout master
git reset --hard HEAD~1
set +e  # setup
# ... fails in the simulation, while it works on Windows
git annex adjust --unlock --force
set -e  # setup
