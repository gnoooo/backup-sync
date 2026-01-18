#!/bin/bash

# Script to create formatted print outputs for the project

# All ANSI colors
RESET="\e[0m"
BOLD="\e[1m"
UNDERLINE="\e[4m"
RED="\e[31m"
GREEN="\e[32m"
YELLOW="\e[33m"
BLUE="\e[34m"
MAGENTA="\e[35m"
CYAN="\e[36m"
WHITE="\e[37m"

change_color() {
    local color_code="$1"
    echo -ne "$color_code"
}

# Print a bordered header
print_header() {
    local title="$1"
    local border_char="═"
    local length=${#title}
    local padding=3

    local border="╔"
    for ((i=0; i<length+((padding*2)); i++)); do
        border+="$border_char"
    done
    border+="╗"
    echo "$border"
    echo "║$(printf '%*s' $padding)${title}$(printf '%*s' $padding)║"
    border="╚"
    for ((i=0; i<length+((padding*2)); i++)); do
        border+="$border_char"
    done
    border+="╝"
    echo "$border"
}