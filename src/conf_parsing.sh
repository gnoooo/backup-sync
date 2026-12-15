#!/bin/bash

# Script to manage .conf parsing for backup configurations
# Uses global variables for simplicity
# Format: INI-style with support for duplicate sections and multiple values

# Global variables
declare -g -A CONFIG=()
declare -g -a LABELS=()  # Contains indexed labels like "coding:0", "coding:1", "photos:0"

# Expand a leading "~" or "~/" to $HOME, leave everything else untouched
# Usage: path=$(expand_tilde "~/Documents")
expand_tilde() {
    local value="$1"
    if [[ "$value" == "~" ]]; then
        value="$HOME"
    elif [[ "$value" == "~/"* ]]; then
        value="$HOME/${value:2}"
    fi
    printf '%s\n' "$value"
}

# Parse the entire .conf file
# Usage: parse_conf "FileSync.conf"
# Results stored in global CONFIG array and LABELS array
# LABELS contains indexed labels like "coding:0", "coding:1" for duplicate labels
parse_conf() {
    local conf_file="$1"
    
    if [[ ! -f "$conf_file" ]]; then
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}File $conf_file not found${RESET}" >&2
        return 1
    fi
    
    # Reset global arrays
    CONFIG=()
    LABELS=()
    local -A label_count=()
    
    local current_section=""
    local current_index=-1
    local indexed_label=""
    
    # Read file line by line
    while IFS= read -r line || [[ -n "$line" ]]; do
        # Remove leading/trailing whitespace
        line=$(echo "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
        
        # Skip empty lines and comments
        if [[ -z "$line" || "$line" =~ ^# ]]; then
            continue
        fi
        
        # Check for section header [label]
        if [[ "$line" =~ ^\[([^]]+)\]$ ]]; then
            current_section="${BASH_REMATCH[1]}"
            
            # Track label count for duplicates
            if [[ -z "${label_count[$current_section]}" ]]; then
                label_count[$current_section]=0
            else
                label_count[$current_section]=$((${label_count[$current_section]} + 1))
            fi
            
            current_index=${label_count[$current_section]}
            indexed_label="$current_section:$current_index"
            
            # Add indexed label to LABELS array
            LABELS+=("$indexed_label")
            
            # Store label name and index
            CONFIG["$indexed_label.label"]="$current_section"
            CONFIG["$indexed_label.index"]="$current_index"
            
            # Initialize arrays as empty
            CONFIG["$indexed_label.dirs"]=""
            CONFIG["$indexed_label.excludes"]=""
            CONFIG["$indexed_label.dest"]=""
            
            continue
        fi
        
        # Check for key = value
        if [[ "$line" =~ ^([^=]+)=(.*)$ ]]; then
            local key="${BASH_REMATCH[1]}"
            local value="${BASH_REMATCH[2]}"
            
            # Remove whitespace around key and value
            key=$(echo "$key" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
            value=$(echo "$value" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
            
            # Expand a leading tilde only (no eval: globs and $(...) stay literal)
            value=$(expand_tilde "$value")
            
            if [[ -z "$current_section" ]]; then
                echo "Warning: Key '$key' found outside of section, ignoring" >&2
                continue
            fi
            
            # Handle different keys
            case "$key" in
                dir)
                    # Append to dirs (newline-separated)
                    if [[ -z "${CONFIG[$indexed_label.dirs]}" ]]; then
                        CONFIG["$indexed_label.dirs"]="$value"
                    else
                        CONFIG["$indexed_label.dirs"]="${CONFIG[$indexed_label.dirs]}"$'\n'"$value"
                    fi
                    ;;
                exclude)
                    # Append to excludes (newline-separated)
                    if [[ -z "${CONFIG[$indexed_label.excludes]}" ]]; then
                        CONFIG["$indexed_label.excludes"]="$value"
                    else
                        CONFIG["$indexed_label.excludes"]="${CONFIG[$indexed_label.excludes]}"$'\n'"$value"
                    fi
                    ;;
                dest)
                    # Only one dest per section
                    CONFIG["$indexed_label.dest"]="$value"
                    ;;
                *)
                    echo "Warning: Unknown key '$key' in section [$current_section], ignoring" >&2
                    ;;
            esac
        fi
    done < "$conf_file"
    
    return 0
}

# Get directories for a label as an array
# Usage: get_dirs "coding:0" dirs_output_array
get_dirs() {
    local indexed_label="$1"
    local -n output_ref="$2"
    
    output_ref=()
    
    while IFS= read -r dir; do
        if [[ -n "$dir" ]]; then
            output_ref+=("$dir")
        fi
    done <<< "${CONFIG[$indexed_label.dirs]}"
}

# Get exclusions for a label as an array
# Usage: get_excludes "coding:0" excludes_output_array
get_excludes() {
    local indexed_label="$1"
    local -n output_ref="$2"
    
    output_ref=()
    
    while IFS= read -r excl; do
        if [[ -n "$excl" ]]; then
            output_ref+=("$excl")
        fi
    done <<< "${CONFIG[$indexed_label.excludes]}"
}

# Get destination for a label (falls back to DEFAULT_DEST from bsync.conf)
# Usage: dest=$(get_dest "coding:0")
get_dest() {
    local indexed_label="$1"
    local dest="${CONFIG[$indexed_label.dest]}"
    [[ -z "$dest" ]] && dest=$(expand_tilde "${DEFAULT_DEST:-}")
    echo "$dest"
}

# Get the label name without index
# Usage: label_name=$(get_label_name "coding:0")  # Returns "coding"
get_label_name() {
    local indexed_label="$1"
    echo "${CONFIG[$indexed_label.label]}"
}

# Get the index of an indexed label
# Usage: index=$(get_label_index "coding:0")  # Returns "0"
get_label_index() {
    local indexed_label="$1"
    echo "${CONFIG[$indexed_label.index]}"
}

# Get all indexed labels matching a specific label name
# Usage: get_labels_by_name "coding" matching_labels_array
get_labels_by_name() {
    local label_name="$1"
    local -n output_ref="$2"
    
    output_ref=()
    for indexed_label in "${LABELS[@]}"; do
        if [[ "${CONFIG[$indexed_label.label]}" == "$label_name" ]]; then
            output_ref+=("$indexed_label")
        fi
    done
}

# Get unique label names (without duplicates)
# Usage: get_unique_labels unique_labels_array
# parameter is output array name
get_unique_labels() {
    local -n output_ref="$1"
    
    output_ref=()
    local -A seen=()
    
    for indexed_label in "${LABELS[@]}"; do
        local label_name=$(get_label_name "$indexed_label")
        if [[ -z "${seen[$label_name]}" ]]; then
            seen[$label_name]=1
            output_ref+=("$label_name")
        fi
    done
}

# Display the entire configuration
print_config() {
    for indexed_label in "${LABELS[@]}"; do
        label_name=$(get_label_name "$indexed_label")
        label_index=$(get_label_index "$indexed_label")
        
        echo "$(change_color "$CYAN")>>> $(change_color "$RESET$BOLD")Processing label:$(change_color "$RESET") $label_name $(change_color "$DIM")(#$label_index)$(change_color "$RESET")"
        
        echo "    $(change_color "$BOLD")Indexed Label:$(change_color "$RESET") $indexed_label"
        
        dest=$(get_dest "$indexed_label")
        echo "    $(change_color "$BOLD")Dest:$(change_color "$RESET") $dest"
        
        declare -a dirs
        get_dirs "$indexed_label" dirs
        
        echo "    $(change_color "$BOLD")Directories (${#dirs[@]}):$(change_color "$RESET")"
        for dir in "${dirs[@]}"; do
            echo "      - $dir"
        done
        
        declare -a excludes
        get_excludes "$indexed_label" excludes
        
        echo "    $(change_color "$BOLD")Exclusions (${#excludes[@]}):$(change_color "$RESET")"
        for excl in "${excludes[@]}"; do
            echo "      - $excl"
        done
        
        echo ""
        
        dirs=()
        excludes=()
    done
}
