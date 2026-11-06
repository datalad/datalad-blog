---
title: 'A guide to the adjusted branch (unlocked)'
date: 2026-11-04T12:00:00+01:00
author:
- Jiameng Wu
tags:
- DataLad
- git-annex
- Windows
- adjusted branch
cover:
  image: cover.webp
  alt: An orange tree branch with whole oranges and, grafted onto its tip, one peeled orange.
  relative: true
description: >
  How git-annex's adjusted branch works on Windows, where resetting it breaks, and how to test for it, with every example run on Linux and Windows side by side.
showToc: true
hidemeta: false
disableHLJS: true
disableShare: false
hideSummary: false
---

On Windows, every DataLad dataset lives on an **adjusted branch**.
It is a handful of git refs, a git filter, and one rule about which branch is the real one.
Once you know these, its surprises make sense.

The examples below are one continuous story, cut into small pieces, each shown with its output side by side: a normal branch on Linux, and the adjusted branch on Windows.
To run them yourself, download the script for [Linux](story-linux.sh) or for [Windows](story-windows.sh) (for Git Bash).
Versions used: git-annex 10.20261026 and DataLad 1.8.0 on both machines, with git 2.43.0 on Linux and git 2.56.0 in Git Bash on Windows 11.

## Lock & unlock

A **locked** file is a read-only file that holds the content and sits in the annex store `.git/annex/objects/`, named by its **key** (git-annex's name for the object, e.g. `MD5E-s8--f75b….bin`: the size in bytes, `s8`, plus the **checksum**, a fingerprint of the content). The work tree only holds a **symlink** (a tiny file that just points to another path). Writing to it fails with `Permission denied`. `datalad unlock` replaces the symlink with a writable copy in the work tree. `datalad save` stores the edit as a new read-only object in the annex store and replaces the file in the work tree with the new symlink. The old object simply stays in the annex store and can be retrieved by checking out the associated commit.

On Windows there is no such thing as a locked file, because symlinks don't work there (thus crippled filesystem).
A Windows user only ever sees normal, writable files in a DataLad dataset.
Instead, git-annex keeps two copies of each annexed file: one in `.git/annex/objects/`, and a writable one in the work tree. 
Upon `datalad create`, git-annex automatically checks out an adjusted branch, `adjusted/master(unlocked)`. This is where the second copy lives. It is called **unlocked**[^fn:modes] because every annexed file in it is unlocked. So each annexed file is either dropped or on disk twice. 

<!-- brick: 00-locked -->
{{< dlcols >}}
{{% dlcol title="Linux" %}}
```console
$ # create stays on master
$ datalad create repo && cd repo
create(ok): /tmp/…/repo (dataset)

$ echo "content" > file.bin
$ datalad save -m "add file"
add(ok): file.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # a symlink into the annex store, where the content is read-only
$ ls -l file.bin
lrwxrwxrwx 116 file.bin -> .git/annex/objects/X2/Zj/MD5E-s8--f75b….bin/MD5E-s8--f75b….bin

$ # git records a symlink (mode 120000)
$ git ls-tree HEAD file.bin
120000 blob af2b030…  file.bin

$ # unlock replaces the symlink with a writable copy
$ datalad unlock file.bin
[INFO] Unlocking files 
[INFO] Recording unlocked state in git 
[INFO] Completed unlocking files 
unlock(ok): file.bin (file)

$ ls -l file.bin
-rw-r--r-- 8 file.bin

$ # the symlink -> file switch is staged as a typechange
$ git status
On branch master
Changes to be committed:
  (use "git restore --staged <file>..." to unstage)
  typechange: file.bin

$ echo "new content" > file.bin
$ datalad save -m "edit file"
add(ok): file.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # save stores the new content as a new read-only object and puts a new symlink in place
$ ls -l file.bin
lrwxrwxrwx 118 file.bin -> .git/annex/objects/w2/Vg/MD5E-s12--f8a6….bin/MD5E-s12--f8a6….bin
```
{{% /dlcol %}}
{{% dlcol title="Windows" %}}
```console
$ # create detects a crippled filesystem and checks out the adjusted branch by itself
$ datalad create repo && cd repo
[INFO] Detected a filesystem without fifo support. 
[INFO] Disabling ssh connection caching. 
[INFO] Detected a crippled filesystem. 
[INFO] Entering an adjusted branch where files are unlocked as this filesystem does not support locked files. 
[INFO] Switched to branch 'adjusted/master(unlocked)' 
[INFO]  
create(ok): C:\…\repo (dataset)

$ echo "content" > file.bin
$ datalad save -m "add file"
add(ok): file.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # a regular, writable file with the content
$ ls -l file.bin
-rw-r--r-- 8 file.bin

$ # git records a regular file (mode 100644)
$ git ls-tree HEAD file.bin
100644 blob a21bb0d…  file.bin

$ # unlock has nothing to do, no "unlock(ok)"
$ datalad unlock file.bin
[INFO] Unlocking files 
[INFO] Completed unlocking files 

$ ls -l file.bin
-rw-r--r-- 8 file.bin

$ # nothing changed
$ git status
On branch adjusted/master(unlocked)
nothing to commit, working tree clean

$ echo "new content" > file.bin
$ datalad save -m "edit file"
add(ok): file.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # still a regular file, now with the new content
$ ls -l file.bin
-rw-r--r-- 12 file.bin
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

## master & adjusted/master(unlocked)

Does that mean the history is managed differently on the adjusted branch? Not really. A **commit** is a snapshot of all files plus a reference to its parent commit; following the parents back gives the history. A **branch** is just a bookmark: a name that points to one commit and moves forward whenever you commit on it. **HEAD** marks what you have checked out: it points to a branch, and through it to that branch's newest commit, whose snapshot your work tree shows. **`master`** (or `main`) is the default branch git checks out when a new repository is created. 

The adjusted branch, `adjusted/master(unlocked)`, is a branch like any other. It points to one specific commit, "git-annex adjusted branch", whose parent is the tip of `master`, so its history is exactly `master`'s plus that one commit. git-annex made that commit, not you, and its only change is what `--summary` reports: `mode change 120000 => 100644` for every annexed file in the tree. `master` is called the adjusted branch's **corresponding branch**.

<!-- brick: 01-refs -->
{{< dlcols >}}
{{% dlcol title="Linux" %}}
```console
$ # HEAD is your last commit
$ git log --oneline --decorate --summary -2
3ac59df (HEAD -> master) edit file
26ca99a add file
 create mode 120000 file.bin

$ # only master
$ git branch
  git-annex
* master
```
{{% /dlcol %}}
{{% dlcol title="Windows" %}}
```console
$ # HEAD is the "git-annex adjusted branch" commit: it turns the symlink into a regular file; your last commit is below it
$ git log --oneline --decorate --summary -3
6c1191a (HEAD -> adjusted/master(unlocked)) git-annex adjusted branch
 mode change 120000 => 100644 file.bin
95790da (master) edit file
500fb52 add file
 create mode 120000 file.bin

$ # adjusted branch checked out, master next to it
$ git branch
* adjusted/master(unlocked)
  git-annex
  master
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

Why is the adjusted branch necessary? Let's understand how `master` behaves on a crippled filesystem. 

<!-- brick: 02-two-shapes -->
{{< dlcols >}}
{{% dlcol title="Linux" %}}
```console
$ # already on master, the symlink is followed
$ cat file.bin
new content
```
{{% /dlcol %}}
{{% dlcol title="Windows" %}}
```console
$ # leave the adjusted branch, switch to master
$ git switch master
Switched to branch 'master'

$ # no symlink to follow, only a regular file that contains the literal path
$ cat file.bin
.git/annex/objects/w2/Vg/MD5E-s12--f8a6….bin/MD5E-s12--f8a6….bin

$ # a regular file of 118 bytes (the path), not 12 (the content)
$ ls -l file.bin
-rw-r--r-- 118 file.bin

$ # git records 120000 (symlink), not 100644 (regular file)!
$ git ls-tree HEAD file.bin
120000 blob 4488793…  file.bin

$ # back to the adjusted branch: the content is there again
$ git switch "adjusted/master(unlocked)"
Switched to branch 'adjusted/master(unlocked)'

$ cat file.bin
new content
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

Notice that git still records the mode `120000` (symlink) on `master` on Windows, but we just said that symlinks don't work here. On `master` with `core.symlinks=false` (set by git-annex), git cannot create the symlink, so it writes a regular file whose content is the link target path. It is not a broken symlink, it is not a symlink at all. This is why you cannot work on `master` on Windows: annexed files there contain a path, not your data. git keeps recording mode `120000` deliberately, so the history stays exactly as on Linux. To decide whether such a file was modified, git compares its content, the path text, with the recorded link target. 

| | `master` | `adjusted/master(unlocked)` |
|---|---|---|
| annexed files are | locked | unlocked |
| git mode | `120000` (symlink) | `100644` (regular file) |
| git stores | a **symlink target** (the object's path): `.git/annex/objects/…/<key>/<key>` | a **pointer** (a small text that names the object by its key): `/annex/objects/<key>` |
| read by | the operating system | git-annex, whose hooks put the content on disk |
| work tree gets | a symlink to the content; on Windows, a text file holding the path | a regular file with the content |

{{< dldetails summary="Under the hood: how does git-annex replace the pointer by its content?" id="the-clean-and-smudge-filter" >}}
{{% dlmd %}}
It takes two git mechanisms: a filter that git runs on every file passing between the work tree and the repository, and hooks that git runs after a checkout or merge.
{{% /dlmd %}}

<!-- brick: 03-filter -->
{{< dlcols >}}
{{% dlcol title="Linux" %}}
```console
$ # the filter is set up here too ...
$ git check-attr filter -- file.bin
file.bin: filter: annex

$ cat .git/info/attributes

* filter=annex

$ git config --get-regexp '^filter\.annex'
filter.annex.smudge git-annex smudge -- %f
filter.annex.clean git-annex smudge --clean -- %f
filter.annex.process git-annex filter-process

$ ls .git/hooks | grep -v sample
post-checkout
post-merge
post-receive
pre-commit
pre-push

$ # ... but git stores a symlink, so the filter has nothing to do
$ git cat-file -p :file.bin
.git/annex/objects/w2/Vg/MD5E-s12--f8a6….bin/MD5E-s12--f8a6….bin

$ cat file.bin
new content
```
{{% /dlcol %}}
{{% dlcol title="Windows" %}}
```console
$ # every path goes through the annex filter
$ git check-attr filter -- file.bin
file.bin: filter: annex

$ cat .git/info/attributes

* filter=annex

$ git config --get-regexp '^filter\.annex'
filter.annex.smudge git-annex smudge -- %f
filter.annex.clean git-annex smudge --clean -- %f
filter.annex.process git-annex filter-process

$ # post-checkout and post-merge run "git annex smudge --update"
$ ls .git/hooks | grep -v sample
post-checkout
post-merge
post-receive
pre-commit
pre-push

$ # git stores a pointer, git-annex put the content on disk
$ git cat-file -p :file.bin
/annex/objects/MD5E-s12--f8a6….bin

$ cat file.bin
new content
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

{{% dlmd %}}
- **clean** runs on `git add`: it moves the content into the annex and hands git the pointer.
- **smudge** runs on checkout. git-annex's smudge filter does not write the content: it writes the pointer and notes the file, and the hook below fills in the content right after the checkout, if the content is present. (Large files would otherwise pass through git's memory.)

Three pieces make this work, and `git annex init` writes all three:

1. the **driver** in `.git/config` (`filter.annex.*`): *how* to run the filter;
2. the **assignment** in `.git/info/attributes` (`* filter=annex`): *which paths* use it;
3. the **hooks** in `.git/hooks/`: `post-checkout` and `post-merge` run `git annex smudge --update`, which replaces the pointers the filter wrote with the content.

A driver without an assignment is never called.
To check a repository, ask git (`git check-attr filter -- <path>` prints `annex` or `unspecified`) rather than reading `.git/config`.

The same pieces exist on Linux, but on a normal branch files are locked and git stores symlinks, so the filter has nothing to do.
{{% /dlmd %}}
{{< /dldetails >}}

## How your work reaches `master`

You work on the adjusted branch, but only what reaches `master` counts; anything else can be lost. So how does your work get there?

git-annex uses a third **ref** (a named reference to a commit, such as HEAD; a branch is one kind of ref) `refs/basis/adjusted/master(unlocked)`, to sync between the corresponding branch and the adjusted branch; for `datalad save` this is a purely local `git annex sync` (`--no-push --no-pull`). 
`basis` records which `master` commit the adjusted branch was built from. 
git-annex keeps this record separately because `master` itself can change under its feet, for example when someone pushes into your repository.
When you `datalad save` on the adjusted branch, this happens in order:

1. DataLad stores the content as a new object in the annex store and commits a pointer to that object on the adjusted branch.
2. git-annex replays this commit on top of `basis`, recording the file as a symlink to the object, as on Linux.
3. `basis` moves to the replayed commit, and `master` is set to the same commit.
4. git-annex makes a new adjusting commit on top. It takes your tree as it is, so the unlocked file in your work tree stays untouched.

![The local sync during datalad save: replay on top of basis, master follows, new adjusting commit on top](sync.svg)

So after a sync that carried something over, `HEAD` is a fresh adjusting commit, not your last commit, and `HEAD~1` is the tip of `master`.
A plain `git commit` works too, but with two caveats: it lands on the adjusted branch, on top of the adjusting commit, and reaches `master` only at the next sync (`save`, `update` or `push`); and on a normal branch it records a file you unlocked as unlocked (mode `100644`), while `datalad save` would have locked it again. So stick to `datalad save`.
git-annex only replays commits that come after an adjusting commit; that becomes important when you reset.

<!-- brick: 04-save -->
{{< dlcols >}}
{{% dlcol title="Linux" %}}
```console
$ # only master: your commits
$ git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/
3ac59df (master) edit file
26ca99a add file
f949e5b [DATALAD] new dataset
```
{{% /dlcol %}}
{{% dlcol title="Windows" %}}
```console
$ # master and basis on your last commit, the adjusted branch one adjusting commit above
$ git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/
6c1191a (adjusted/master(unlocked)) git-annex adjusted branch
95790da (master, refs/basis/adjusted/master(unlocked)) edit file
500fb52 add file
07b40fc [DATALAD] new dataset
0cf32cf commit before entering adjusted branch
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

`push` runs the same local sync as `save`, then publishes only `master` and `git-annex`: the adjusted branch and `basis` never leave your machine, and a collaborator on Linux sees an ordinary dataset. `update` does more. On Linux, `datalad update --how=merge` is a plain `git merge` of `origin/master`. On Windows, it runs `git annex sync --pull`, in three steps:

1. As in a `save`, commits on the adjusted branch that have not reached `master` yet are replayed on top of `basis`, and `master` follows, unless it has moved on its own.
2. If your local `master` has moved on its own, its commits are merged on top of `basis`, and `master` is set to the result, something a `save` never does.
3. The sibling's commit is merged on top of `basis`, not into the adjusted branch, where the unlocked files would cause needless merge conflicts. `basis` and `master` move to the merge result, and this time git-annex does not reuse your tree: the incoming files are not in it yet, and in `basis` they are recorded as symlinks. So it builds the new adjusting commit afresh from `basis`, converting every symlink into an unlocked file.

![What datalad update does on an adjusted branch: your commit replayed onto basis, master's own commit and the sibling's commit merged on top of basis, a new adjusting commit built from basis](sync-update.svg)

## Resetting on the adjusted branch

To me, personally, being able to go back and rewrite history is the whole point of version control.
If you only ever move forward, a digital lab notebook serves you as well as git or DataLad.
Because every decision can be undone, you can try things and take wrong turns without fear.
In a team, reset is also how you adopt history your collaborators rewrote: a merge would keep the discarded commits, and your next `push` would bring them right back.

On a normal branch, going back is a single `git reset`. On the adjusted branch, it is where things truly break and what led me to writing this guide. 

### What happens with a plain `git reset --hard` on the adjusted branch?

Say you save some data, then accidentally overwrite it with junk, and you want the junk commit gone:

<!-- brick: 05-reset-view -->
{{< dlcols >}}
{{% dlcol title="Linux" %}}
```console
$ echo "data" > data.bin
$ datalad save -m "add data"
add(ok): data.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # unlock to modify
$ datalad unlock data.bin
[INFO] Unlocking files 
[INFO] Recording unlocked state in git 
[INFO] Completed unlocking files 
unlock(ok): data.bin (file)

$ echo "junk" > data.bin
$ datalad save -m "overwrite with junk"
add(ok): data.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # drop the junk commit
$ git reset --hard HEAD~1
HEAD is now at 544800b add data

$ # data again
$ cat data.bin
data

$ # the junk commit is gone
$ git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
544800b (master) add data
3ac59df edit file
26ca99a add file
f949e5b [DATALAD] new dataset
```
{{% /dlcol %}}
{{% dlcol title="Windows" %}}
```console
$ echo "data" > data.bin
$ datalad save -m "add data"
add(ok): data.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # always unlocked
$ echo "junk" > data.bin
$ datalad save -m "overwrite with junk"
add(ok): data.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # drop the last commit with HEAD~1?
$ git reset --hard HEAD~1
HEAD is now at d56eacd overwrite with junk

$ # nope! HEAD~1 is master's copy of the junk commit, only the adjusting commit is gone
$ # drop one more?
$ git reset --hard HEAD~1
HEAD is now at cf4c030 add data

$ # still not data: the path to data's object, master's symlink form
$ cat data.bin
.git/annex/objects/f3/2G/MD5E-s5--6137….bin/MD5E-s5--6137….bin

$ # master and basis still on the junk commit, the adjusted branch below them
$ git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
d56eacd (master, refs/basis/adjusted/master(unlocked)) overwrite with junk
cf4c030 (adjusted/master(unlocked)) add data
95790da edit file
500fb52 add file
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

The first reset removed git-annex's adjusting commit, and with it the unlocked copies in your work tree.
Every commit below it is a `master` commit, which records files as symlinks, so no matter how far back you reset, `data.bin` only ever holds the symlink's target path (the content itself is still safe in the annex store).
Meanwhile neither `basis` nor `master` has moved: both still point at the junk commit. And you are still on `adjusted/master(unlocked)`.

So you give up on getting the content back to the work tree and keep working:

<!-- brick: 09-reset-below-basis -->
{{< dlcols >}}
{{% dlcol title="Linux" %}}
```console
$ # data is back, keep working
$ echo "precious" > precious.bin
$ datalad save -m "add precious data"
add(ok): precious.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # "add precious data" on top of "add data"
$ git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
9687243 (master) add precious data
544800b add data
3ac59df edit file
26ca99a add file

$ git log --all --oneline --no-decorate --grep "add precious data"
9687243 add precious data

$ ls
data.bin
file.bin
precious.bin
```
{{% /dlcol %}}
{{% dlcol title="Windows" %}}
```console
$ # keep working
$ echo "precious" > precious.bin
$ datalad save -m "add precious data"
add(ok): precious.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # a new adjusting commit on top of master, junk included; "add precious data" is not in master ...
$ git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
0059e08 (adjusted/master(unlocked)) git-annex adjusted branch
d56eacd (master, refs/basis/adjusted/master(unlocked)) overwrite with junk
cf4c030 add data
95790da edit file

$ # ... and "add precious data" is on no branch at all
$ git log --all --oneline --no-decorate --grep "add precious data"

$ # precious.bin sits inside the adjusting commit instead, and so does data.bin's way back to data
$ git log -1 --stat --oneline --no-decorate
0059e08 git-annex adjusted branch
 data.bin     | 2 +-
 precious.bin | 1 +
 2 files changed, 2 insertions(+), 1 deletion(-)

$ # precious.bin is still on disk, for now
$ ls
data.bin
file.bin
precious.bin
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

`datalad save` reports `ok`, but "add precious data" is nowhere.
git-annex only carries over commits made on top of an adjusting commit; the first reset removed it, so your new commit is skipped. git-annex still puts a new adjusting commit on top of `basis`, which holds the should-be-discarded junk commit but not the should-be-committed precious commit. That new adjusting commit takes the tree of your last commit as it is, so by mistake it includes `precious.bin`, as well as `data.bin`'s change back from junk to data. Your file is still on disk, but its commit is already gone from every branch. 

Meanwhile a collaborator pushes a commit to the sibling, and you `update` as usual:

<!-- brick: 13-update-loss -->
{{< dlcols >}}
{{% dlcol title="Linux" %}}
```console
$ datalad update --how=merge -s sibling
[INFO] Fetching updates for Dataset(/tmp/…/repo) 
[INFO] Start enumerating objects 
[INFO] Start counting objects 
[INFO] Start compressing objects 
merge(ok): . (dataset) [Merged sibling/master]
update.annex_merge(ok): . (dataset) [Merged annex branch]
update(ok): . (dataset)
action summary:
  merge (ok: 1)
  update (ok: 1)
  update.annex_merge (ok: 1)

$ git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
caf5fc5 (master) add theirs
9687243 add precious data
544800b add data
3ac59df edit file

$ # precious.bin is still there, next to theirs.bin
$ ls
data.bin
file.bin
precious.bin
theirs.bin

$ # data, as after the reset
$ cat data.bin
data
```
{{% /dlcol %}}
{{% dlcol title="Windows" %}}
```console
$ datalad update --how=merge -s sibling
[INFO] Fetching updates for Dataset("C:\…\repo") 
[INFO] Start enumerating objects 
[INFO] Start counting objects 
[INFO] Start compressing objects 
update.annex_sync(ok): . (dataset) [Ran git-annex-sync]
update(ok): . (dataset)
action summary:
  update (ok: 1)
  update.annex_sync (ok: 1)

$ # the collaborator's commit on top of the junk, a new adjusting commit on top; no precious data anywhere
$ git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -4 HEAD master
8c3026a (adjusted/master(unlocked)) git-annex adjusted branch
1e1845c (master, refs/basis/adjusted/master(unlocked)) add theirs
d56eacd overwrite with junk
cf4c030 add data

$ # precious.bin is gone: the adjusted branch was rebuilt from basis
$ ls
data.bin
file.bin
theirs.bin

$ # and the junk is back: master never dropped it
$ cat data.bin
junk
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

`precious.bin` is gone, and the junk is back. That's because `update` builds the adjusted branch afresh from `basis`, which has never seen `precious.bin` or the reset on the junk. And that's why the adjusted branch is considered _disposable_.

The rule: **never move the adjusted branch backwards.**

Even discarding an *unsaved* edit has a catch:

<!-- brick: 06-reset-pointer -->
{{< dlcols >}}
{{% dlcol title="Linux" %}}
```console
$ echo "content" > notes.bin
$ datalad save -m "add notes"
add(ok): notes.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ datalad unlock notes.bin
[INFO] Unlocking files 
[INFO] Recording unlocked state in git 
[INFO] Completed unlocking files 
unlock(ok): notes.bin (file)

$ echo "edited" > notes.bin
$ git reset --hard
HEAD is now at 2e0aab6 add notes

$ git status
On branch master
nothing to commit, working tree clean

$ # the content: git restored the symlink
$ cat notes.bin
content

$ git checkout -- .
$ cat notes.bin
content
```
{{% /dlcol %}}
{{% dlcol title="Windows" %}}
```console
$ echo "content" > notes.bin
$ datalad save -m "add notes"
add(ok): notes.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ echo "edited" > notes.bin
$ git reset --hard
HEAD is now at 9363553 git-annex adjusted branch

$ # git calls the work tree clean ...
$ git status
On branch adjusted/master(unlocked)
nothing to commit, working tree clean

$ # ... but the file holds the pointer, not the content: no hook ran after the reset
$ cat notes.bin
/annex/objects/MD5E-s8--f75b….bin

$ # post-checkout runs "git annex smudge --update"
$ git checkout -- .

$ # the content is back
$ cat notes.bin
content
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

The content is still in the annex, but the work tree holds the pointer.
`git reset` writes the pointer and fires no hook, so `git annex smudge --update` never runs (see [how git-annex replaces the pointer by its content](#the-clean-and-smudge-filter) above).
`git checkout -- .` fires `post-checkout`, which runs it.
Beware: `git status`, `git diff` and `datalad status` all call such a file clean, because the pointer matches what is committed.
Only looking at the content shows the problem.

### How to reset the adjusted branch correctly

If you have followed the tale of the adjusted branch so far, you probably already have an idea how to do a proper reset on Windows. Here is the recipe[^fn:synced-reset]:

1. check out the corresponding branch: `git checkout master`
2. reset as usual: `git reset --hard <target>`
3. rebuild the adjusted branch: `git annex adjust --unlock --force`

<!-- brick: 10-reset-corresponding -->
{{< dlcols single="true" >}}
{{% dlcol title="Windows" %}}
```console
$ # leave the adjusted branch
$ git checkout master
Switched to branch 'master'

$ # reset the real history to before the junk
$ git reset --hard ':/add data'
HEAD is now at cf4c030 add data

$ # rebuild the adjusted branch from the reset master
$ git annex adjust --unlock --force
adjust  
Switched to branch 'adjusted/master(unlocked)'
ok

$ git branch
* adjusted/master(unlocked)
  git-annex
  master

$ # master and basis are reset, the adjusted branch sits on top of them
$ git log --oneline --decorate --decorate-refs=refs/heads/ --decorate-refs=refs/basis/ -3
1444cdf (adjusted/master(unlocked)) git-annex adjusted branch
cf4c030 (master, refs/basis/adjusted/master(unlocked)) add data
95790da edit file

$ # precious.bin does not come back: it never reached master
$ ls
data.bin
file.bin

$ # but junk is gone!
$ cat data.bin
data
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

DataLad does these steps in `datalad update --how=reset`, to reset to the sibling's state; it works on adjusted branches since DataLad 1.6.5.

## Dos and don'ts

| | do | don't |
|---|---|---|
| edit files | on `adjusted/master(unlocked)` | on `master` (files hold paths, not data) |
| commit | `datalad save` | `git commit` (reaches `master` only at the next sync) |
| discard unsaved edits | `git reset --hard`, then `git checkout -- .` | stop after `git reset --hard` (pointer files) |
| discard commits | reset `master`, then `git annex adjust --unlock --force`; or `datalad update --how=reset` | `git reset --hard HEAD~N` on `adjusted/master(unlocked)` |
| look at history | `git log master` | read `HEAD` as your last commit |

## Bonus: Why adjusted-branch bugs slip through, and how to test for them

Many tests in DataLad's test suite are skipped on Windows. Not because there is no Windows to run them on (there is Windows CI), and not because an adjusted branch cannot be had on Linux (it always can). They are skipped because Windows has no normal branch: a test that silently relies on normal-branch behavior fails there for reasons unrelated to what it tests, and the easy fix is to skip it. The code paths that only run on the adjusted branch end up as the ones without tests.

**What normal-branch behavior means.** A test relies on it when it assumes that

1. `HEAD` is the tip of `master`, so `HEAD~1` is your previous commit (see [master & adjusted/master(unlocked)](#master--adjustedmasterunlocked));
2. a commit is in `master` right away, without a sync (see [How your work reaches `master`](#how-your-work-reaches-master));
3. a reset moves the history (see [Resetting on the adjusted branch](#resetting-on-the-adjusted-branch));
4. annexed files are symlinks: read-only, mode `120000` (see [Lock & unlock](#lock--unlock)).

**Strategy 1: write tests that do not rely on normal-branch behavior.** Most of the four assumptions can be avoided in the test itself, and then the same test holds on every branch:

- Compare against the corresponding branch, not `HEAD`: on the adjusted branch `HEAD` is the adjusting commit, and its hash changes with every sync. Ask for the corresponding branch instead (`git rev-parse master`, or in DataLad `repo.get_corresponding_branch()`).
- Name commits, do not count them from `HEAD`: `HEAD~1` is your previous commit on a normal branch and only the tip of `master` on the adjusted branch, as the first reset brick shows. Use the commit's hash, or count from `master`.
- Build history with `datalad save`, not `git commit`: a plain commit on the adjusted branch reaches `master` only at the next sync, so a test that commits with git and then inspects `master` sees nothing.
- Check the outcome, not the report: tests assert on three levels, a result record saying `ok`, matching commit hashes, and the content being there, and each level alone can miss a problem. After `git reset --hard`, a file holding only the pointer passes the first two: the status is clean and the hashes match, and only reading the file shows that its content is missing. Can a test also pass the first and the third level, but not the second? Check out [the puzzle below](#a-puzzle-for-the-curious-mind).
- Where behavior really differs, assert the difference: ask `repo.is_managed_branch()` and assert what each kind of branch should do. DataLad's `test_unlock.py` gets halfway: on a normal branch it expects a saved file to be read-only and `datalad unlock` to report `ok`, but on the adjusted branch it only skips these checks instead of asserting what happens there.
- Make siblings bare: create a test's sibling with `git init --bare`, not `datalad create`. On Windows a created dataset has an adjusted branch of its own, and a `push` only moves its `master`: its work tree and its own next `save` never see the pushed commits, so the test ends up exercising the sibling's adjusted branch instead of what it meant to.

**Strategy 2: run every test on three legs.** Instead of skipping, run each test on a normal branch, an adjusted branch and a crippled filesystem, so that every part of it actually runs, on Linux too. The normal branch is the baseline that checks parity with git. The adjusted branch (`git annex adjust --unlock` on a filesystem with symlinks) exercises the branch logic behind assumptions 1 to 3. The crippled filesystem adds the filesystem consequences behind assumption 4, such as path text instead of a symlink on `master`. On Windows only the normal leg is impossible, so only that leg is skipped.

**Strategy 3: know what can be simulated where.** A crippled filesystem can be simulated on Linux by setting `annex.crippledfilesystem=true` before the dataset is created; git-annex then takes its Windows code path:

<!-- brick: 14-simulate -->
{{< dlcols single="true" >}}
{{% dlcol title="Linux" %}}
```console
$ # pretend the filesystem is crippled, before the dataset exists
$ export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=annex.crippledfilesystem GIT_CONFIG_VALUE_0=true
$ cd .. && datalad create sim && cd sim
[INFO] Filesystem does not allow removing write bit from files.
|   Detected a crippled filesystem. 
[INFO] Disabling core.symlinks. 
[INFO] Entering an adjusted branch where files are unlocked as this filesystem does not support locked files. 
[INFO] Switched to branch 'adjusted/master(unlocked)' 
create(ok): /tmp/…/sim (dataset)

$ echo "1" > one.bin
$ datalad save -m "add one"
add(ok): one.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ echo "2" > two.bin
$ datalad save -m "add two"
add(ok): two.bin (file)
save(ok): . (dataset)
action summary:
  add (ok: 1)
  save (ok: 1)

$ # the correct reset from above ...
$ git checkout master
Switched to branch 'master'

$ git reset --hard HEAD~1
git-annex: git status will show one.bin to be modified, since content availability has changed and git-annex was unable to update the index. This is only a cosmetic problem affecting git status; git add, git commit, etc won't be affected. To fix the git status display, you can run: git-annex restage
HEAD is now at dd79480 add one

$ # ... fails in the simulation, while it works on Windows
$ git annex adjust --unlock --force
adjust  
error: Your local changes to the following files would be overwritten by checkout:
  one.bin
Please commit your changes or stash them before you switch branches.
Aborting
failed
adjust: 1 failed
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

Almost everything in this post reproduces in this simulation: the adjusting commit, `basis`, path text on `master`, the pointer after a reset and the swallowed `save`.
The exception is shown above. Whenever git swaps an annexed file between its symlink form and its unlocked form while the content is present, the simulated repository believes the file is modified, because the matching bookkeeping exists only in git-annex's Windows build, behind a compile-time switch. No setting changes that. Since the switch is decided when git-annex is built, not by the filesystem, a Linux filesystem without symlinks, such as a FAT-formatted drive, should not change it either; we have not tested that.
It shows as a "git-annex restage" warning after `git reset --hard`, as the failing `adjust` above, as a failing switch from `master` back to the adjusted branch, and as a failing `datalad update` after the resets, so the data loss on `update` cannot be replayed in the simulation either. These are the cases to leave to Windows CI.

| | Linux | Windows |
|---|---|---|
| normal branch | yes | no: skip this leg |
| adjusted branch | yes, with `git annex adjust` | yes |
| crippled filesystem | simulated; swapping file forms with content present: expected failure | yes |

Skip and expected failure are different tools for the two gaps above: the normal branch that Windows cannot have, and the swap that the simulation cannot reproduce. Skip a test where its case cannot even be set up, which is only the normal leg on Windows: there is nothing to learn. Mark a test as an expected failure (`pytest.mark.xfail(strict=False)`) where the case is meaningful and passes on real Windows but the simulation cannot reproduce it, and attach the mark only under the simulation, for example when the filesystem is crippled yet can still create symlinks. The test then still runs and documents the gap, an unexpected pass is no error, and on Windows CI it is an ordinary test that has to pass.

### A puzzle for the curious mind

Say you switched to `master` by accident, saved a file there, switched back to the adjusted branch, saved another file, and pushed. The simulation cannot play this one through: on Linux, switching back already fails. Here is what you did on Windows:

<!-- brick: 15-puzzle -->
{{< dlcols single="true" >}}
{{% dlcol title="Windows" %}}
```console
$ cd .. && datalad create puzzle && cd puzzle
$ git init -q --bare ../puzzle-sibling.git
$ datalad siblings add -s sibling --url ../puzzle-sibling.git
$ datalad push --to sibling
$ datalad clone ../puzzle-sibling.git ../collaborator

$ # by accident on master
$ git checkout master
$ echo "first" > saved-on-master.bin
$ datalad save -m "save on master"

$ # back to the adjusted branch
$ git checkout "adjusted/master(unlocked)"
$ echo "second" > saved-on-adjusted.bin
$ datalad save -m "save on the adjusted branch"
$ datalad push --to sibling
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

1. Which of the two files, `saved-on-master.bin` and `saved-on-adjusted.bin`, are in your work tree, on the adjusted branch, on `master`, and on the sibling?

Then your collaborator adds a file and pushes it, and you `update`:

<!-- brick: 16-puzzle-update -->
{{< dlcols single="true" >}}
{{% dlcol title="Windows" %}}
```console
$ # your collaborator adds a file and pushes it
$ datalad -C ../collaborator update --how=merge
$ echo "third" > ../collaborator/saved-on-sibling.bin
$ datalad -C ../collaborator save -m "save on sibling"
$ datalad -C ../collaborator push --to origin

$ # you update
$ datalad update --how=merge -s sibling
```
{{% /dlcol %}}
{{< /dlcols >}}
<!-- /brick -->

2. Which files are where now?
3. And after a second `datalad push`?

And the open question this guide leaves you with: how could the tests for `save`, `update` and `push` be improved to catch this? Consider contributing a pull request to [DataLad](https://github.com/datalad/datalad), and don't forget to tag me [@just-meng](https://github.com/just-meng) ;)

[^fn:modes]: `git annex adjust` has other modes too (`--lock`, `--fix`, `--hide-missing`, `--unlock-present`), which this guide does not cover.
[^fn:synced-reset]: With a git-annex from before its June 2026 fix ([avoid unnecessary synced branches](https://git-annex.branchable.com/todo/avoid_uncessary_synced_branches/)), also delete a leftover `synced/master` before rebuilding the adjusted branch, with `git branch -D synced/master`. Otherwise the next sync merges the discarded commits back in ([datalad#7772](https://github.com/datalad/datalad/issues/7772)).
