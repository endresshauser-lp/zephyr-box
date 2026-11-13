#!/bin/bash
set -e

printf "\u1b[32m
███████╗███████╗██████╗ ██╗  ██╗██╗   ██╗██████╗       ██████╗  ██████╗ ██╗  ██╗
╚══███╔╝██╔════╝██╔══██╗██║  ██║╚██╗ ██╔╝██╔══██╗      ██╔══██╗██╔═══██╗╚██╗██╔╝
  ███╔╝ █████╗  ██████╔╝███████║ ╚████╔╝ ██████╔╝█████╗██████╔╝██║   ██║ ╚███╔╝
 ███╔╝  ██╔══╝  ██╔═══╝ ██╔══██║  ╚██╔╝  ██╔══██╗╚════╝██╔══██╗██║   ██║ ██╔██╗
███████╗███████╗██║     ██║  ██║   ██║   ██║  ██║      ██████╔╝╚██████╔╝██╔╝ ██╗
╚══════╝╚══════╝╚═╝     ╚═╝  ╚═╝   ╚═╝   ╚═╝  ╚═╝      ╚═════╝  ╚═════╝ ╚═╝  ╚═╝
\033[m\n"

printenv

# Check that the required env variables are set, the others are optional.
if [[ -z "$PYTHON_VENV" ]];
then
    echo "PYTHON_VENV not defined"
    exit 1
fi
if [[ -z "$WEST_WORKSPACE" ]];
then
    echo "WEST_WORKSPACE not defined"
    exit 1
fi
if [[ -z "$PROJECT_ROOT" ]];
then
    echo "PROJECT_ROOT not defined"
    exit 1
fi

# Update CA certificates to include custom certificates, such as those for
# corporate proxies
sudo update-ca-certificates

# Create and/or activate python virtual environment
SYSTEM_PYTHON_VERSION=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')
if [ -d "$PYTHON_VENV" ];
then
    VENV_PYTHON_VERSION=""
    if [ -f "$PYTHON_VENV/pyvenv.cfg" ];
    then
        VENV_PYTHON_VERSION=$(sed -n 's/^version\(_info\)\?[[:space:]]*=[[:space:]]*\([0-9]\+\.[0-9]\+\).*/\2/p' "$PYTHON_VENV/pyvenv.cfg" | head -n 1)
    fi

    if [ "$VENV_PYTHON_VERSION" != "$SYSTEM_PYTHON_VERSION" ] || [ ! -x "$PYTHON_VENV/bin/python3" ] || [ ! -d "$PYTHON_VENV/lib/python$SYSTEM_PYTHON_VERSION" ];
    then
        echo "Python version mismatch (venv: ${VENV_PYTHON_VERSION:-unknown}, system: $SYSTEM_PYTHON_VERSION). Recreating virtual environment..."
        rm -rf "${PYTHON_VENV:?}"
        python3 -m venv "$PYTHON_VENV"
    else
        echo "Python already initialized"
    fi
else
    python3 -m venv "$PYTHON_VENV"
fi
. "$PYTHON_VENV/bin/activate"

# Initialize and/or update west work space
cd "$WEST_WORKSPACE"

if [ "$RUN_OFFLINE" = "false" ]; then
    pip3 install west jsonschema
fi

if [ -d "$WEST_WORKSPACE/.west" ];
then
    echo "West already initialized"
else
    west init --local "$PROJECT_ROOT"
fi

if [ "$RUN_OFFLINE" = "false" ]; then
    west update
fi

if [ "$RUN_OFFLINE" = "false" ]; then
    # Install pip requirements for zephyr
    pip3 install --verbose --upgrade --no-cache-dir \
        --requirement "$WEST_WORKSPACE/zephyr/scripts/requirements.txt"

    # Install pip requirements for project, if set as REQUIREMENTS_TXT
    if [ -f "$REQUIREMENTS_TXT" ];
    then
        pip3 install --verbose --upgrade --no-cache-dir \
            --requirement "$REQUIREMENTS_TXT"
    else
        echo "requirements.txt not found (path:'$REQUIREMENTS_TXT'). No action."
    fi
fi

west zephyr-export

# Execute project specific startup logic, if specified as ON_DOCKER_STARTUP
if [ -f "$ON_DOCKER_STARTUP" ];
then
    dos2unix "$ON_DOCKER_STARTUP"
    . "$ON_DOCKER_STARTUP"
    # env may have been modified
    printenv
else
    echo "No project specific startup script found (path:'$ON_DOCKER_STARTUP'). No action."
fi

# Execute command passed as arguments in specified directory
if [[ -z "$CMD_WORK_DIR" ]];
then
    CMD_WORK_DIR="$PROJECT_ROOT"
    echo "No custom working dir specified. defaulting to '$PROJECT_ROOT'"
fi
cd "$CMD_WORK_DIR"
"$@"
