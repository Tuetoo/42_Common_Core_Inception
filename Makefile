# Usage:
# make			Build images and start all containers
# make stop		Stop containers (data preserved)
# make start	Restart stopped containers
# make down		Remove containers + network (data preserved)
# make re		Full rebuild
# make clean	Remove containers + images + volumes
# make fclean	Remove everything including host data directories
# make ps		Show container status
# make logs		Show logs (make logs s=nginx)

LOGIN			:= jiezhang
COMPOSE_FILE	:= srcs/docker-compose.yml
COMPOSE			:= docker compose -f $(COMPOSE_FILE)

DATA_PATH		:= /home/jiezhang/data

GREEN	:= \033[0;32m
YELLOW	:= \033[1;33m
CYAN	:= \033[0;36m
RESET	:= \033[0m

.PHONY: all stop start down re clean fclean rebuild ps logs setup-hosts

all: create-dirs
	@echo "$(GREEN) Building all Docker images...$(RESET)"
	@$(COMPOSE) up --build -d
	@echo ""
	@echo "$(GREEN)⎷ ALL containers are running !$(RESET)"
	@echo "$(CYAN)  WordPress: https://$(LOGIN).42.fr$(RESET)"
	@echo "$(CYAN)  WP Admin:  https://$(LOGIN).42.fr/wp-admin$(RESET)"
	@echo "$(CYAN)  Adminer:   https://$(LOGIN).42.fr/adminer/$(RESET)"
	@echo "$(CYAN)  Static:    https://$(LOGIN).42.fr/static/$(RESET)"
	@echo "$(CYAN)  Portainer: https://$(LOGIN).42.fr/portainer/$(RESET)"

create-dirs:
	@echo "$(YELLOW)  Creating host data directories at $(DATA_PATH)...$(RESET)"
	@mkdir -p $(DATA_PATH)/wordpress 
	@mkdir -p $(DATA_PATH)/mariadb
	@mkdir -p $(DATA_PATH)/static 
	@echo "$(GREEN) Directories ready.$(RESET)"


stop:
	@echo "$(YELLOW)  Stopping containers...$(RESET)"
	@$(COMPOSE) stop

start:
	@echo "$(GREEN)  Starting containers...$(RESET)"
	@$(COMPOSE) start

down:
	@echo "$(YELLOW)  Removing containers and network...$(RESET)"
	@$(COMPOSE) down

re: down all

clean:
	@echo "$(YELLOW)  Removing containers, images, and volumes...$(RESET)"
	@$(COMPOSE) down --rmi all -v --remove-orphans

fclean: clean
	@echo "$(YELLOW)  Removing host data directories...$(RESET)"
	sudo rm -rf $(DATA_PATH)/wordpress
	sudo rm -rf $(DATA_PATH)/mariadb
	sudo rm -rf $(DATA_PATH)/static
	@echo "$(GREEN)  Docker volumes removed.$(RESET)"
	@echo "$(GREEN)  Full clean complete.$(RESET)"

rebuild: fclean all

ps:
	@$(COMPOSE) ps

logs:
	@$(COMPOSE) logs -f $(s)

setup-hosts:
	@echo "$(YELLOW)  Adding jiezhang.42.fr to /etc/hosts...$(RESET)"
	@grep -q "jiezhang.42.fr" /etc/hosts || \
		sudo sh -c 'echo "127.0.0.1 jiezhang.42.fr" >> /etc/hosts'
	@echo "$(GREEN) /etc/hosts updated.$(RESET)"