FROM splunk/splunk:9.2.1

USER root
RUN sudo microdnf -y --nodocs install jq git findutils  

# Pre-build app frameworks if needed
COPY --chown=splunk:splunk ./Splunk4DFIR /opt/splunk/etc/apps/Splunk4DFIR
RUN sudo git clone https://github.com/stoykovstoyk/splunk4dfir-dependencies.git /opt/splunk/etc/apps/Splunk4DFIR/bin/evtx2splunk || true
RUN sudo chown -R splunk:splunk /opt/splunk/etc/apps/Splunk4DFIR/bin/evtx2splunk
RUN sudo pip3 install -r /opt/splunk/etc/apps/Splunk4DFIR/bin/evtx2splunk/requirements.txt || true

# Pull static resources
RUN sudo curl -s https://raw.githubusercontent.com/stoykovstoyk/splunk4dfir-dependencies/refs/heads/main/dependencies/threathunting-keywords.csv -o /opt/splunk/etc/apps/Splunk4DFIR/lookups/threathunting-keywords.csv || true
RUN sudo curl -s https://raw.githubusercontent.com/stoykovstoyk/splunk4dfir-dependencies/refs/heads/main/dependencies/drivers.csv -o /opt/splunk/etc/apps/Splunk4DFIR/lookups/loldrivers.csv || true
RUN sudo curl -s https://raw.githubusercontent.com/stoykovstoyk/splunk4dfir-dependencies/refs/heads/main/dependencies/suspicious_http_user_agents_list.csv -o /opt/splunk/etc/apps/Splunk4DFIR/lookups/suspicious_http_user_agents_list.csv || true
RUN sudo chown -R splunk:splunk /opt/splunk/etc/apps/Splunk4DFIR/lookups/

# AUTOMATION FIX: Direct XML Modification
RUN find /opt/splunk/etc/apps/Splunk4DFIR/ -name "hayabusa.xml" -exec sed -i 's/`hayabusa`/index=*/g' {} + || true

# Apply configuration limits cleanly
RUN mkdir -p /opt/splunk/etc/system/local && printf '[settings]\nmax_upload_size = 102400\nsplunkdConnectionTimeout = 86400\nconnectionTimeout = 86400\n' > /opt/splunk/etc/system/local/web.conf
RUN printf '[any]\nmax_content_length = 107374182400\n' > /opt/splunk/etc/system/local/limits.conf

# Force Splunk to search all indexes (*) by default for the admin user
RUN mkdir -p /opt/splunk/etc/users/admin/user-prefs/local && \
    printf '[general]\ndefault_earliest_time = -24h@h\ndefault_latest_time = now\nsearch_index = *\n' > /opt/splunk/etc/users/admin/user-prefs/local/user-prefs.conf

RUN chown -R splunk:splunk /opt/splunk/etc/system/local
RUN chown -R splunk:splunk /opt/splunk/etc/users/
