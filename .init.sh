#!/bin/bash

# Ensure we create multiverse inside user's home
home_matching="^$HOME/.*$"
if ! [[ "$(pwd)" =~ $home_matching ]]; then
	echo "Please execute in a subdirectory of $HOME"
	exit 1
fi

LATEST_VERSION="19.0"
ODOOFIN_VERSION="18.0"

echo "Starting"

root=$(pwd)
root_master="$root/master"
root_src="$root/src"
root_venvs="$root/venvs"
root_odoofin="$root/odoofin"

### Cloning and configuring odoo/support-tools
echo -e "\t Init support-tools"
git -C "$root" clone --branch "master" git@github.com:odoo/support-tools.git 2> /dev/null
python3 -c "import pkg_resources; pkg_resources.require(open('$root/support-tools/requirements.txt',mode='r'))" 2>&1 | grep -q "" && (echo -e "\t\t Installing support-tools requirements..." && pip3 install -r "$root/support-tools/requirements.txt" >/dev/null) 

# LATEST_VERSION=$(python3 -c "import os; import sys; sys.path.append(os.path.abspath('/home/flhu/odoo-support-setup/support-tools')); from oes.utils.constant import get_master_version; print(get_master_version())")

### Cloning odoo/internal
echo -e "\t Init internal"
git -C "$root" clone --branch "master" git@github.com:odoo/internal.git 2> /dev/null
psql -l | grep -q meta || createdb meta > /dev/null
psql -l | grep -q meta && psql meta < $root/internal/setup/meta.sql > /dev/null 2>&1

### Cloning master repos
mkdir -p $root_master
mkdir -p $root_src
mkdir -p $root_venvs
for i in "odoo" "enterprise" "design-themes" "upgrade" "upgrade-util"
do
	git -C $root_master clone --branch "master" "git@github.com:odoo/$i.git" 2> /dev/null

	git -C "$root_master/$i" remote rename origin $i 2> /dev/null
	git -C "$root_master/$i" remote set-url --push $i no_push
	if [[ $i =~ (odoo|enterprise)$ ]]; then
		git -C "$root_master/$i" remote add $i-dev git@github.com:odoo-dev/$i.git 2> /dev/null
	fi

	# Check if requirements for odoo and upgrade are met, else install them.
	if [[ $i =~ (odoo|upgrade)$ ]]; then
		if ! [ -d "$root_venvs/master" ]; then
			virtualenv $root_venvs/master >/dev/null
		fi
		source $root_venvs/master/bin/activate
		python3 -c "import pkg_resources; pkg_resources.require(open('$root_master/$i/requirements.txt',mode='r'))" 2>&1 | grep -q "" && (echo -e "\t Installing $i requirements in virtual environment " && pip3 install -r "$root_master/$i/requirements.txt" >/dev/null)
		deactivate
	fi

	# Create the worktree branch for oe-support
	if [[ $i =~ (odoo|enterprise|design-themes)$ ]]; then
		git -C "$root_master/$i" fetch "$i" "$LATEST_VERSION"
		git -C "$root_master/$i" worktree add --track -b "$LATEST_VERSION" "$root_src/$i" "$i/$LATEST_VERSION"

		if  [[ $i == "odoo" ]]; then
			if ! [ -d "$root_venvs/$LATEST_VERSION" ]; then
				virtualenv $root_venvs/$LATEST_VERSION >/dev/null
			fi
			source $root_venvs/$LATEST_VERSION/bin/activate
			python3 -c "import pkg_resources; pkg_resources.require(open('$root_src/$i/requirements.txt',mode='r'))" 2>&1 | grep -q "" && (echo "Installing $i requirements in virtual environment..." && pip3 install -r "$root_src/$i/requirements.txt" >/dev/null )
			deactivate
		fi
	fi
done

mkdir -p $root_odoofin
for i in "odoo" "enterprise" "odoofin"
do
	git -C $root_odoofin clone --branch "$ODOOFIN_VERSION" "git@github.com:odoo/$i.git" 2> /dev/null
	if [[ $i =~ (odoo|odoofin)$ ]]; then
		if ! [ -d "$root_venvs/$ODOOFIN_VERSION" ]; then
			virtualenv $root_venvs/$ODOOFIN_VERSION >/dev/null
		fi
		source $root_venvs/$ODOOFIN_VERSION/bin/activate
		python3 -c "import pkg_resources; pkg_resources.require(open('$root_odoofin/$i/requirements.txt',mode='r'))" 2>&1 | grep -q "" && (echo -e "\t Installing $i requirements in virtual environment " && pip3 install -r "$root_odoofin/$i/requirements.txt" >/dev/null)
		deactivate
	fi
done

$root/support-tools/oe-support.py config src "$root_src"
$root/support-tools/oe-support.py config internal "$root/internal"
$root/support-tools/oe-support.py config venvs-dir "$root_venvs"