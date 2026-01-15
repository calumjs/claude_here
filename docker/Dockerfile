# claude_here Docker image
# Runs Claude Code CLI in an isolated container
# Inspired by: https://github.com/GordonBeeming/copilot_here

# Use Node.js base image (required for Claude Code)
FROM node:20-slim

# Set non-interactive frontend to avoid prompts during package installation
ENV DEBIAN_FRONTEND=noninteractive

# Install essential tools
RUN apt-get update && apt-get install -y \
  curl \
  git \
  ca-certificates \
  && rm -rf /var/lib/apt/lists/*

# ARG for the Claude Code version - defaults to latest
ARG CLAUDE_CODE_VERSION=latest

# Install Claude Code CLI globally via npm
RUN if [ "$CLAUDE_CODE_VERSION" = "latest" ]; then \
      npm install -g @anthropic-ai/claude-code; \
    else \
      npm install -g @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}; \
    fi

# Set the working directory for the container
WORKDIR /work

# Use the existing 'node' user (UID 1000) instead of creating a new one
# This avoids issues with UID conflicts and HOME directory mismatches
USER node
ENV HOME=/home/node

# Default command - start Claude Code in interactive mode
CMD [ "claude" ]
