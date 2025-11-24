#!/usr/bin/env bash
# Title             :   sshp.sh
# Description       :   Facilitates SSH connection through PAM CyberArk Jump Host
# Author            :   George Vaideanu
# E-Mail            :   george@vaideanu.ro
# Creation Date     :   26-October-2022
# Latest Update     :   23-November-2025
# Version           :   4.1
# Usage             :   ./sshp.sh -h
# Notes             :   SSH wrapper script for PAM CyberArk, loading custom configs to target server upon connection
# ====================================================================================================

# ============================================================================
#                         CONFIGURATION SECTION
# ============================================================================
# Modify the variables below according to your environment
# For production use, consider moving these to a separate config file

# --- User Authentication Settings ---
USR_521="YOUR_USER_ID"                    # Your user ID for PAM authentication
export PIN=""                              # Your 6-digit static PIN (required for PASS auth method)
export AUTH_METHOD="KEY"                   # Authentication method: KEY or PASS
SSH_KEY_PATH="${HOME}/.ssh/pam_key"       # Path to SSH private key
SSH_KEY_TTL="360"                          # SSH key age threshold in minutes (6 hours)

# --- Logging Configuration ---
LOG_DIR_NAME="sshp-terminal-logs"         # Directory name for session logs
ROOT_DIR_PATH="${HOME}"                   # Base path for log directory
CURRENT_YEAR=$(date +%Y)
CURRENT_MONTH="$(date +%m)"
CURRENT_DAY="$(date +%d)"
LOG_DATE="$(date +%d-%B-%Y_%H%M%S)"       # Log filename timestamp format
LOG="${ROOT_DIR_PATH}/${LOG_DIR_NAME}/${CURRENT_YEAR}/${CURRENT_MONTH}/${CURRENT_DAY}/${CI}_${LOG_DATE}.log"

# --- Network & Proxy Settings ---
PROXY="tsocks"                             # SOCKS proxy for Linux (must be pre-installed and configured)

# --- PAM CyberArk Settings ---
export CONN_REASON="System maintenance"    # Default connection reason (comment out for manual input)
PAM_USR="pamuser01"                        # Default PAM user account
PAM_DOM="pam.example.com"                 # PAM domain/jump host address

# --- Custom Configuration Files ---
# These files will be sourced on the target system after connection
export CUST_CONF="yes"                                        # Enable/disable custom config loading
export CUST_PATH_NIX="/path/to/custom_conf_unix"             # Path to Unix/Linux custom config
export CUST_PATH_NIX_CHKSUM="REPLACE_WITH_ACTUAL_CHECKSUM"   # SHA512 checksum for Unix config
export CUST_PATH_VIOS="/path/to/custom_conf_vios"            # Path to VIOS custom config
export CUST_PATH_VIOS_CHKSUM="REPLACE_WITH_ACTUAL_CHECKSUM"  # SHA512 checksum for VIOS config




# ============================================================================
#                    END OF CONFIGURATION SECTION
# ============================================================================
# Do not modify below this line unless you know what you're doing
# ============================================================================

# ============================================================================
#                      COMMAND LINE ARGUMENT PARSING
# ============================================================================

# Parse command line options and arguments
# Supports: -3 (infra03), -u <user>, -k (KEY auth), -p (PASS auth), 
#           -d (debug), -c (no custom config), -h (help)

while getopts :3u:kpdch OPTION; do
	case ${OPTION} in
		1) 
			PAM_USR="user01"
			PAM_USR_OVRD="true"
		;;
		u)
			PAM_USR="${OPTARG}"
			PAM_USR_OVRD="true"
		;;
		k) export AUTH_METHOD="KEY"
		;;
		p) export AUTH_METHOD="PASS"
		;;
		d) DEBUG="true"
		;;
		c) export CUST_CONF="no"
		;;
		h) usage; exit 0
		;;
		:) echo "Error: Option -$OPTARG requires an argument"; usage; exit 1
		;;
		\?) echo "Error: Invalid option -$OPTARG"; usage; exit 1
		;;
	esac
done

# Remove parsed options, leaving only positional arguments
shift "$(( OPTIND -1 ))" 

# ============================================================================
#                           HELP & USAGE FUNCTION
# ============================================================================

# Display script usage information and available options
usage() {

cat << EOF

Usage: $(basename "${0}") [-3kphd] [-u <user>] ARG [CONN_REASON TOKEN]

Description:
	
    - Script has 2 auth methods, SSH KEY (default) and PIN + TOKEN (use -p switch).
		(If PASS is set as default, switch "-k" makes script use SSH KEY)

    - Default user is $PAM_USR, unless otherwise specified via "-3" or "-u <user>" switch
	
    - AUTH METHOD - SSH KEY
        - CONN_REASON declared: 	automatic connection (CONN_REASON can be declared in variable or as \$2)
        - CONN_REASON undeclared: 	manual connection, need to be specified during prompt
	
    - AUTH METHOD - PASS (OBSOLETE - DO NOT USE!)
        - CONN_REASON declared:     \$2 - TOKEN                        - automatic connection
        - CONN_REASON undeclared:   \$2 - CONN_REASON; \$3 - TOKEN      - automatic connection
        - CONN_REASON not specified at the time of running script     - user is prompted to manually input

    - CUST_CONF
        - If CUST_CONF is set to yes, define files which will be sourced on target server
        - Supported: Linux and AIX under NIX one, VIOS under VIOS one

    - LOGS
        - SSH logs are stored in same DIR from where the script is executed
        - LOG DIR creation offered if DIR not existing

Options:
    -1 user01  			-  user01 user will be used
    -u <user>   		-  manually input desired user
    -k KEY      		-  use SSH key for authentication
    -p PASS     		-  use PASS for authentication
    -d debug    		-  print connection string and go to sleep
	-c no cust_conf  	-  force cust conf not to load
    -h help     		-  Shows this help and exit

ARG:
    Mandatory - System name used for connection

CONN_REASON:
    Optional - Connection reason, if declared, TOKEN must be populated as well in case of PASS auth method

TOKEN:
    Mandatory only if CONN_REASON used 	- Token for authentication (valid only for PASS auth method)
EOF
}

# ============================================================================
#                          VALIDATION FUNCTIONS
# ============================================================================
# These functions perform pre-flight checks to ensure all requirements
# are met before attempting SSH connection

# Check if bash version is 4 or higher (required for associative arrays)
sanity_check_shell_version() {

	if ! [ "${BASH_VERSINFO[0]}" -ge 4 ];then
		printf "\n %-s\n \t%-s\n \t%-s\n\n" \
		"Error:" "- The script requires a minimum version of bash 4 to function properly." \
		"- Current version: ${BASH_VERSINFO[0]}"
		exit 2
	fi
}

# Verify all required external binaries are installed on the system
sanity_check_required_binaries() {

	REQUIRED=( "expect" "tee" "timeout" "realpath" "column")

	for BINARIES in "${REQUIRED[@]}"; do
		if ! type "$BINARIES" > /dev/null 2>&1; then
			MISSING+=("$BINARIES")
		fi
	done

	if [[ -n "$MISSING" ]]; then
		printf "\n%-s\n\t%-s" "Error:" "- One or more required binaries not found on system: "
		for BINARY in "${MISSING[@]}"; do printf "%-s" "\"$BINARY\" ";done
		printf "\n\t%-s\n\n" "- Install them and retry the script." 
		exit 2
	fi
}

# Ensure the user has configured their PAM user ID
sanity_check_pam_user() {

	if [[ "${USR_521}" == "YOUR_USER_ID" ]] || [[ -z "${USR_521}" ]]; then
		cat <<-EOF
		Error:
		- In order for this script to run, you need modify the "USR_521" variable from within the script.
		- Path: $(realpath "${0}")
		EOF
		exit 2
	fi
}

# Verify proxy binary is available on Linux systems
sanity_check_linux_proxy() {

	if [[ "$(uname)" =~ "inux" ]]; then
		if ! type "${PROXY}" > /dev/null 2>&1; then 
			printf "\n%-s\n\t%-s\n\n" "Error:" "- Please check \"PROXY\" variable, entered value: \"${PROXY}\" seems not to be installed on OS!"
			exit 2
		fi
	fi
}

# Ensure at least one argument (target system) is provided
sanity_check_min_1_arg() {

	if [[ ${#} -eq 0 ]]; then
		printf "\nError: Script needs at least 1 argument. See help below:\n"
		usage
		exit 2
	fi
}

# Validate authentication method configuration and prerequisites
sanity_check_auth_method() {

	if [[ "${AUTH_METHOD}" == "KEY" ]]; then 
		if ! [[ -f "${SSH_KEY_PATH}" ]];then
			cat <<-EOF
			Error:
				- SSH key ${SSH_KEY_PATH} does not exist
				- Switch to password by using "-p" option or by modifying default \$AUTH_METHOD inside script
				- For help usage use "-h"
			EOF
			exit 2
		elif [[ $(find "${SSH_KEY_PATH}" -mmin +"${SSH_KEY_TTL}") ]];then
			cat <<-EOF
			Error:
				- SSH key ${SSH_KEY_PATH} is older than $(( SSH_KEY_TTL / 60 )) hours, generate new one
				- Switch to password by using "-p" option or by modifying default \$AUTH_METHOD inside script
				- For help usage use "-h"
			EOF
			exit 2
		fi
	elif [[ "${AUTH_METHOD}" == "PASS" ]]; then
		if [[ -z "${PIN}" ]]; then 
			cat <<-EOF
			Error:
				- In order for this script to run, you need modify the \"PIN\" variable from within the script.
				- Path: \"$(realpath "${0}")\"
			EOF
			exit 2
		elif ! [[ "${PIN}" =~ ^[0-9]{6}$ ]]; then 
			cat <<-EOF
			Error:
				- PIN must be 6 digits, entered: "${PIN}"
			EOF
			exit 2
		fi
	else
		cat <<-EOF
		Error:
			- \$AUTH_METHOD must be set to KEY or PASS , now is "${AUTH_METHOD}"
		EOF
		exit 2
	fi
}

# ============================================================================
#                     ENVIRONMENT SETUP FUNCTIONS
# ============================================================================
# These functions configure variables and settings based on user input
# and system detection before establishing SSH connection

# Extract and assign positional arguments (CI, CONN_REASON, TOKEN)
set_positional_arguments() { 
	
	CI="${1,,}"

	# If CONN_REASON or $3 not specified modify $2 and $3 accordingly
	if [[ -z "${CONN_REASON}" ]] || [[ "$3" =~ ^[0-9]{6}$ ]]; then 
		export CONN_REASON="$2"
		export TOKEN="$3" 
	elif [[ -n "${CONN_REASON}" ]]; then 
		export TOKEN="$2" 
	fi
}

# Determine if connection requires manual input or can proceed automatically
set_manual_mode_based_on_auth_method() {	

	if [[ "${AUTH_METHOD}" == "KEY" ]]; then 
		if [[ -n "${CONN_REASON}" ]]; then
			export MANUAL="off"
		elif [[ -z "${CONN_REASON}" ]]; then
			export MANUAL="on"
		fi
	elif [[ "${AUTH_METHOD}" == "PASS" ]]; then 
		if [[ -n "${CONN_REASON}" ]]; then
			if ! [[ "${TOKEN}" =~ ^[0-9]{6}$ ]]; then
				cat <<-EOF
				Error:
					- CONN_REASON declared but TOKEN is incorrect or undeclared
					- Entered CONN_REASON: "${CONN_REASON}"
					- Entered TOKEN: "${TOKEN}"
				EOF
				usage
				exit 2
			fi
			export MANUAL="off"
		else
			export MANUAL="on"
		fi
	fi
}

# Enable SOCKS proxy on Linux systems for PAM connectivity
set_linux_proxy() {

	if [[ "$(uname)" =~ "inux" ]]; then
		SOCKS="${PROXY}"
	fi
}

# Determine the appropriate domain suffix based on target system naming convention
set_domain_based_on_ci() {

	# Customize these patterns and domains for your environment
	case "${CI}" in
		sys1*|srv*|host*) DOMAIN="example.com" ;;
		*) DOMAIN="example.net" ;;
	esac
}

# Detect target system type and set appropriate default user
# System types: AIX, LINUX, VIOS (Virtual I/O Server), HMC (Hardware Management Console), RMC (Resource Management Console)
set_user_and_host_based_on_ci() {

	# Customize this list with your RMC/special hosts that require specific handling
	RMC_HOSTS=( "rmc-host-01" "rmc-host-02" "special-system-01" )

	# Customize these regex patterns to match your environment's naming conventions
	if [[ "${CI}" =~ ^vios.*v0[1-4]$ ]]; then
		export HOST_TYPE="VIOS"
		[[ $PAM_USR_OVRD ]] || PAM_USR="pamuser02"
	elif [[ "${CI}" =~ ^hmc[0-9].*$ ]]; then
		export HOST_TYPE="HMC"
		[[ $PAM_USR_OVRD ]] || PAM_USR="pamuser02"
	elif grep -qwi "${CI}" <<< "${RMC_HOSTS[@]}"; then
		export HOST_TYPE="RMC"
	elif [[ ${CI} =~ (linux.*|ubuntu.*|rhel.*) ]]; then
		export HOST_TYPE="LINUX"
	else
		export HOST_TYPE="AIX"
	fi

	echo "System identified: ${HOST_TYPE}"
}

# Build SSH command string with appropriate options based on authentication method
set_ssh_connection_string() {

	if [[ "${AUTH_METHOD}" == "KEY" ]]; then 
		SSH="ssh -o StrictHostKeyChecking=no -o PasswordAuthentication=no -o ServerAliveInterval=40 -m hmac-sha2-512 -i ${SSH_KEY_PATH}"
	else
		SSH="ssh -o StrictHostKeyChecking=no -o ServerAliveInterval=40 -m hmac-sha2-512"
	fi
}

# ============================================================================
#                      DEBUGGING & LOGGING FUNCTIONS
# ============================================================================

# Display connection details and pause for debugging (enabled with -d flag)
debug_print_connection() {

	if [[ -n $DEBUG ]]; then
		echo "Executing: ${SOCKS} ${SSH} ${USR_521}@${PAM_USR}@${CI}.${DOMAIN}@${PAM_DOM}"
		echo "| HOST: $CI | MANUAL: $MANUAL | CONN_REASON: \"$CONN_REASON\" | PIN: $PIN | TOKEN: $TOKEN |" | column -t
		echo "sleeping 100000";sleep 100000
	fi
}

# Create hierarchical log directory structure (Year/Month/Day)
create_log_dir() {

	mkdir -p "$(dirname "${LOG}")"
}

# ============================================================================
#                     SSH CONNECTION & EXPECT AUTOMATION
# ============================================================================

# Spawn SSH connection using Expect to automate authentication and post-connection tasks
# Handles: password/key authentication, connection reason input, privilege escalation,
#          custom config sourcing, and checksum verification
spawn_ssh_under_expect() {
	# Set timeout just under typical TMOUT value (3600 seconds)

	exec expect -c "
		
		#################
		# Prerequisites #
		#################

		set timeout -1
		set manual \$env(MANUAL)
		set pin \$env(PIN)
		set token \$env(TOKEN)
		set conn_reason \$env(CONN_REASON)
		set host_type \$env(HOST_TYPE)
		set cust_conf \$env(CUST_CONF)
		set cust_path_nix \$env(CUST_PATH_NIX)
		set cust_path_vios \$env(CUST_PATH_VIOS)
		set cust_path_nix_chksum \$env(CUST_PATH_NIX_CHKSUM)
		set cust_path_vios_chksum \$env(CUST_PATH_VIOS_CHKSUM)
		set auth_method \$env(AUTH_METHOD)
		spawn ${SOCKS} ${SSH} ${USR_521}@${PAM_USR}@${CI}.${DOMAIN}@${PAM_DOM}
		#exp_internal 1

		#########################
		# Authentication - PASS #
		#########################
		
		if {\$auth_method == \"PASS\"} {
			expect \"*password*\" {
				after 500
				if {\$manual == \"on\"} {
					send -- \"\$pin\"
					stty -echo
					expect_user {
						-re \"(.*)\\n\" {
							send -- \"\$expect_out(1,string)\r\"
						}
					}
					stty echo
				} elseif {\$manual == \"off\"} {
					send -- \"\$pin\$token\r\"
				}
			}
		}

		#####################
		# Connection reason #
		#####################

		expect \"*required to specify a reason for this operation*\" {
			after 500
			if {\$manual == \"on\"} {
				expect_user {
					-re \"(.*)\\n\" {
						send -- \"\$expect_out(1,string)\r\"
					}
				}
			} elseif {\$manual == \"off\"} {
				send -- \"\$conn_reason\r\"
			}
		}
		
		#####################################
		# Source cust conf to target server #
		#####################################
		
		if {\$host_type == \"LINUX\" || \$host_type == \"AIX\"} {
			expect {
				-re {\\\$|infra0.@[gG].*} {

					send -- \"sudo su -\r\"
					send -- \"bash\r\"

					if {\$cust_conf == \"yes\"} {

						if {\$host_type == \"AIX\"} {
							send -- \"/opt/freeware/bin/sha512sum \$cust_path_nix\r\"
						} elseif {\$host_type == \"LINUX\"} {
							send -- \"/usr/bin/sha512sum \$cust_path_nix\r\"
						}

						expect {
							-timeout 5
							timeout {
								send \"\003\r\" # If timeout, send cancel
								send -- \"clear\r\"
								puts \"No output received for more than 5 seconds after sending command. Sent Ctrl+C.\"
							}

							-re {file or directory in the path name does not exist|cannot open|No such file or directory} {
								send -- \"clear\r\"
								puts \"Could not get sha512sum for \$cust_path_nix .\"
							}

							-re \"(\\\w{128})\" {
								set actual_chksum \$expect_out(1,string)
								if {\$actual_chksum eq \$cust_path_nix_chksum } {
									puts \"Checksum matches! Sourcing file\"
									send -- \"source \$cust_path_nix\r\"
									send -- \"clear\r\"
									puts \"File sourced!\"
								} else {
									puts \"Checksums mismatched!\"
								}
							}
						}

					} else {
						send -- \"clear\r\"
					}
				}
			}
		
		} elseif {\$host_type == \"VIOS\"} {
			expect {
				-re {\\\$} {

					send -- \"/usr/ios/cli/ioscli oem_setup_env\r\"
					send -- \"/bin/bash\r\"
					
					if {\$cust_conf == \"yes\"} {

						send -- \"/opt/freeware/bin/sha512sum \$cust_path_vios\r\"

						expect {
							-timeout 5
							timeout {
								send \"\003\r\" # If timeout, send cancel
								send -- \"clear\r\"
								puts \"No output received for more than 5 seconds after sending command. Sent Ctrl+C.\"
							}

							-re {file or directory in the path name does not exist|cannot open|No such file or directory} {
								send -- \"clear\r\"
								puts \"Could not get sha512sum for \$cust_path_vios .\"
							}

							-re \"(\\\w{128})\" {
								set actual_chksum \$expect_out(1,string)
								if {\$actual_chksum eq \$cust_path_vios_chksum } {
									puts \"Checksum matches! Sourcing file\"
									send -- \"source \$cust_path_vios\r\"
									send -- \"clear\r\"
									puts \"File sourced!\"
								} else {
									puts \"Checksums mismatched!\"
								}
							}	
						}

					} else {
						send -- \"clear\r\"
					}

				}
			}

		} elseif {\$host_type == \"RMC\" || \$host_type == \"HMC\"} {
			expect {
				-re {infra0.@ch|hscpe@ch|glchbs-sp} {
					send -- \"clear\r\"
				}
			}
		}
		
		interact timeout 3599 { send \"000\" }
		#exp_internal 0
	" 2>/dev/null | tee -ai "${LOG}"
}

# ============================================================================
#                           MAIN EXECUTION FLOW
# ============================================================================

# Orchestrate all validation, setup, and connection steps
main() {
	sanity_check_shell_version
	sanity_check_required_binaries
	sanity_check_pam_user
	sanity_check_linux_proxy
	sanity_check_min_1_arg "$@"
	sanity_check_auth_method
	set_positional_arguments "$@"
	set_manual_mode_based_on_auth_method
	set_linux_proxy
	set_domain_based_on_ci
	set_user_and_host_based_on_ci
	set_ssh_connection_string
	debug_print_connection
	create_log_dir
	spawn_ssh_under_expect
}

main "$@"