#!/bin/bash

# Tarball manager for pre-sync archiving

# Create a tarball of all source directories for a given label
create_label_tarball() {
    local indexed_label=$1
    local tarball_dir=$2
    local timestamp=$(date +"%Y-%m-%d_%H-%M-%S")
    
    declare -a dirs excludes
    get_dirs "$indexed_label" dirs
    get_excludes "$indexed_label" excludes
    
    # Extract clean label name (remove index)
    local label_name=$(echo "$indexed_label" | sed 's/\[[0-9]*\]//')
    local tarball_name="${label_name}_${timestamp}.tar.gz"
    local tarball_path="${tarball_dir}/${tarball_name}"
    
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Creating tarball: $tarball_name"
    
    # Build tar command with exclusions
    local tar_cmd="tar -I pigz -cvf '$tarball_path'"
    
    # Add exclude patterns
    for exc in "${excludes[@]}"; do
        tar_cmd+=" --exclude='$(basename "$exc")'"
    done
    
    # Add directories
    for dir in "${dirs[@]}"; do
        tar_cmd+=" -C '$(dirname "$dir")' '$(basename "$dir")'"
    done
    
    if [[ $DRY_RUN -eq 1 ]]; then
        echo -e "${YELLOW}${BOLD}(dry-run)${RESET} Would create: ${CYAN}$tarball_path${RESET}"
        return 0
    fi
    
    # Create tarball directory if it doesn't exist
    mkdir -p "$tarball_dir"
    
    # Execute tar command
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Executing: $tar_cmd"
    eval "$tar_cmd"
    
    if [[ $? -eq 0 ]]; then
        local size=$(du -h "$tarball_path" | cut -f1)
        echo -e "${GREEN}✓${RESET} Tarball created: ${CYAN}$tarball_name${RESET} (${size})"
        echo "$tarball_path"
        return 0
    else
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}Failed to create tarball${RESET}" >&2
        return 1
    fi
}

# Create a full tarball of all labels at once
create_full_tarball() {
    local tarball_dir=$1
    local timestamp=${SNAPSHOT_DATETIME:-$(date +"%Y-%m-%d_%H-%M-%S")}
    local tarball_name="bsync_full_${timestamp}.tar.gz"
    local tarball_path="${tarball_dir}/${tarball_name}"
    
    echo -e "${BLUE}${BOLD}Creating full backup tarball...${RESET}" >&2
    
    # Get all unique labels
    declare -a unique_labels
    get_unique_labels unique_labels
    
    if [[ ${#unique_labels[@]} -eq 0 ]]; then
        echo -e "${YELLOW}No labels found in configuration${RESET}" >&2
        return 1
    fi
    
    # Collect all directories and exclusions from all labels
    declare -a all_dirs all_excludes
    
    for label_name in "${unique_labels[@]}"; do
        declare -a matching_labels
        get_labels_by_name "$label_name" matching_labels
        
        for indexed_label in "${matching_labels[@]}"; do
            declare -a dirs excludes
            get_dirs "$indexed_label" dirs
            get_excludes "$indexed_label" excludes
            
            all_dirs+=("${dirs[@]}")
            all_excludes+=("${excludes[@]}")
        done
    done
    
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Total directories to archive: ${#all_dirs[@]}" >&2
    
    # Build tar command with full paths to preserve directory structure
    local tar_cmd="tar czf '$tarball_path'"
    
    # Add exclusions with full paths
    for exc in "${all_excludes[@]}"; do
        tar_cmd+=" --exclude='$exc'"
    done
    
    # Add all directories and files with full paths
    for dir in "${all_dirs[@]}"; do
        # Check if it's a file or directory and if it exists
        if [[ -e "$dir" ]]; then
            tar_cmd+=" '$dir'"
        elif [[ $VERBOSE -eq 1 ]]; then
            echo "(verbose) Warning: '$dir' does not exist, skipping" >&2
        fi
    done
    
    if [[ $DRY_RUN -eq 1 ]]; then
        echo -e "${YELLOW}${BOLD}(dry-run)${RESET} Would create: ${CYAN}$tarball_path${RESET}" >&2
        echo -e "${YELLOW}${BOLD}(dry-run)${RESET} Including ${#all_dirs[@]} directories" >&2
        return 0
    fi
    
    # Create tarball directory if it doesn't exist
    mkdir -p "$tarball_dir"
    
    # Execute tar command with progress
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Executing: $tar_cmd" >&2
    echo -e "${CYAN}Creating archive...${RESET}" >&2
    eval "$tar_cmd"
    
    if [[ $? -eq 0 ]]; then
        local size=$(du -h "$tarball_path" | cut -f1)
        echo -e "${GREEN}${BOLD}Full tarball created:${RESET} ${CYAN}$tarball_name${RESET} (${size})" >&2
        echo "$tarball_path"
        return 0
    else
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}Failed to create full tarball${RESET}" >&2
        return 1
    fi
}

# Send tarball to destination using rsync
send_tarball() {
    local tarball_path=$1
    local dest=$2
    
    if [[ ! -f "$tarball_path" ]]; then
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}Tarball not found: $tarball_path${RESET}" >&2
        return 1
    fi
    
    local tarball_name=$(basename "$tarball_path")
    echo -e "${CYAN}Sending tarball to destination...${RESET}"
    
    local cmd="rsync $RSYNC_OPT --info=progress2 '$tarball_path' '$dest/'"
    
    if [[ $DRY_RUN -eq 1 ]]; then
        echo -e "${YELLOW}${BOLD}(dry-run)${RESET} Would send: ${CYAN}$tarball_name${RESET} to ${MAGENTA}$dest${RESET}"
        return 0
    fi
    
    # Ensure destination exists
    mkdir -p "$dest"
    
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Executing: $cmd"
    eval "$cmd"
    
    if [[ $? -eq 0 ]]; then
        echo -e "Tarball sent: ${CYAN}$tarball_name${RESET}"
        return 0
    else
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}Failed to send tarball${RESET}" >&2
        return 1
    fi
}
