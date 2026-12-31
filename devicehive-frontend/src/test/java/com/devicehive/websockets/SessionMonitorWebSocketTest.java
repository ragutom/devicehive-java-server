package com.devicehive.websockets;

/*
 * #%L
 * DeviceHive Frontend Logic
 * %%
 * Copyright (C) 2016 DataArt
 * %%
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 * #L%
 */

import com.devicehive.application.WebSocketConfig;
import com.devicehive.messages.handler.WebSocketClientHandler;
import com.devicehive.service.DeviceCommandService;
import com.devicehive.service.DeviceNotificationService;
import com.devicehive.websockets.util.SessionMonitor;
import org.junit.jupiter.api.Test;
import org.springframework.boot.autoconfigure.websocket.servlet.UndertowWebSocketServletWebServerCustomizer;
import org.springframework.boot.web.embedded.undertow.UndertowServletWebServerFactory;
import org.springframework.boot.web.servlet.context.AnnotationConfigServletWebServerApplicationContext;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.MapPropertySource;
import org.springframework.http.server.ServerHttpRequest;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.web.servlet.DispatcherServlet;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.PongMessage;
import org.springframework.web.socket.WebSocketHandler;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.server.standard.UndertowRequestUpgradeStrategy;
import org.springframework.web.socket.server.support.DefaultHandshakeHandler;

import java.net.InetAddress;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.WebSocket;
import java.nio.ByteBuffer;
import java.security.Principal;
import java.util.Map;
import java.util.concurrent.CompletionStage;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;

class SessionMonitorWebSocketTest {

    @Test
    void exchangesScheduledControlFramesWithAnIdleClient() throws Exception {
        CountDownLatch clientPings = new CountDownLatch(2);
        CountDownLatch clientClosed = new CountDownLatch(1);
        try (AnnotationConfigServletWebServerApplicationContext context =
                     new AnnotationConfigServletWebServerApplicationContext()) {
            context.getEnvironment().getPropertySources().addFirst(new MapPropertySource(
                    "test-properties", Map.of("dh.websocket.ping.cron", "0/2 * * * * *")));
            context.register(LoopbackWebSocketConfig.class, SessionMonitor.class);
            context.registerBean(WebSocketRequestProcessor.class, () -> mock(WebSocketRequestProcessor.class));
            context.registerBean(DeviceCommandService.class, () -> mock(DeviceCommandService.class));
            context.registerBean(DeviceNotificationService.class, () -> mock(DeviceNotificationService.class));
            context.registerBean(WebSocketClientHandler.class, () -> mock(WebSocketClientHandler.class));
            context.refresh();

            String address = context.getBean(UndertowServletWebServerFactory.class).getAddress().getHostAddress();
            URI endpoint = new URI("ws", null, address, context.getWebServer().getPort(), "/websocket", null, null);
            WebSocket client = HttpClient.newHttpClient().newWebSocketBuilder()
                    .buildAsync(endpoint, new WebSocket.Listener() {
                        @Override
                        public CompletionStage<?> onPing(WebSocket webSocket, ByteBuffer message) {
                            clientPings.countDown();
                            return WebSocket.Listener.super.onPing(webSocket, message);
                        }

                        @Override
                        public CompletionStage<?> onClose(WebSocket webSocket, int statusCode, String reason) {
                            clientClosed.countDown();
                            return WebSocket.Listener.super.onClose(webSocket, statusCode, reason);
                        }
                    })
                    .get(10, TimeUnit.SECONDS);

            try {
                RecordingWebSocketHandler handler = context.getBean(RecordingWebSocketHandler.class);
                assertTrue(clientPings.await(10, TimeUnit.SECONDS), "Idle client should receive two control Pings");
                assertTrue(handler.serverPongs.await(10, TimeUnit.SECONDS),
                        "Frontend handler should receive two automatic client Pongs");
                client.sendClose(WebSocket.NORMAL_CLOSURE, "").get(5, TimeUnit.SECONDS);
                assertTrue(clientClosed.await(5, TimeUnit.SECONDS), "Client should receive the Close response");
                assertTrue(handler.serverClosed.await(5, TimeUnit.SECONDS), "Frontend should finish closing the session");
            } finally {
                if (!client.isInputClosed() || !client.isOutputClosed()) {
                    client.abort();
                }
            }
        }
    }

    @Configuration
    @EnableScheduling
    static class LoopbackWebSocketConfig extends WebSocketConfig {
        @Bean
        DispatcherServlet dispatcherServlet() {
            return new DispatcherServlet();
        }

        @Override
        @Bean
        public RecordingWebSocketHandler webSocketHandler() {
            return new RecordingWebSocketHandler();
        }

        @Override
        @Bean
        public DefaultHandshakeHandler handshakeHandler() {
            return new DefaultHandshakeHandler(new UndertowRequestUpgradeStrategy()) {
                @Override
                protected Principal determineUser(ServerHttpRequest request, WebSocketHandler handler,
                                                  Map<String, Object> attributes) {
                    return () -> "synthetic-device";
                }
            };
        }

        @Override
        @Bean
        public UndertowServletWebServerFactory servletWebServerFactory() {
            UndertowServletWebServerFactory factory = super.servletWebServerFactory();
            factory.setAddress(InetAddress.getLoopbackAddress());
            factory.setPort(0);
            new UndertowWebSocketServletWebServerCustomizer().customize(factory);
            return factory;
        }
    }

    static class RecordingWebSocketHandler extends DeviceHiveWebSocketHandler {
        private final CountDownLatch serverPongs = new CountDownLatch(2);
        private final CountDownLatch serverClosed = new CountDownLatch(1);

        @Override
        protected void handlePongMessage(WebSocketSession session, PongMessage message) throws Exception {
            super.handlePongMessage(session, message);
            serverPongs.countDown();
        }

        @Override
        public void afterConnectionClosed(WebSocketSession session, CloseStatus status) throws Exception {
            super.afterConnectionClosed(session, status);
            serverClosed.countDown();
        }
    }
}
