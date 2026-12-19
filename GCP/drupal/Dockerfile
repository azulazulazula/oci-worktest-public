FROM drupal:11.5.1-apache

RUN printf 'Listen 127.0.0.1:8081\n' > /etc/apache2/ports.conf \
    && sed -i 's/<VirtualHost \*:80>/<VirtualHost 127.0.0.1:8081>/' /etc/apache2/sites-available/000-default.conf \
    && printf 'opcache.memory_consumption=64\nmemory_limit=256M\n' \
        > /usr/local/etc/php/conf.d/zz-drupal-test.ini

COPY mpm-prefork.conf /etc/apache2/mods-available/mpm_prefork.conf
