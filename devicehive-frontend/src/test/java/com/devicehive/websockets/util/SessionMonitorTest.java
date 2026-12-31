package com.devicehive.websockets.util;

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

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.BeanCreationException;
import org.springframework.context.annotation.AnnotationConfigApplicationContext;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.MapPropertySource;
import org.springframework.core.env.SystemEnvironmentPropertySource;
import org.springframework.scheduling.TaskScheduler;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.ScheduledAnnotationBeanPostProcessor;
import org.springframework.scheduling.config.CronTask;
import org.springframework.scheduling.config.ScheduledTask;
import org.springframework.web.socket.PingMessage;
import org.springframework.web.socket.WebSocketSession;

import java.io.IOException;
import java.util.Map;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class SessionMonitorTest {

    @Test
    void schedulesDefaultPingEveryThirtySeconds() {
        try (AnnotationConfigApplicationContext context = schedulingContext()) {
            context.refresh();

            assertEquals("0/30 * * * * *", scheduledCron(context));
        }
    }

    @Test
    void schedulesPingUsingExternalEnvironmentOverride() {
        try (AnnotationConfigApplicationContext context = schedulingContext()) {
            context.getEnvironment().getPropertySources().addFirst(new SystemEnvironmentPropertySource(
                    "test-environment", Map.of("DH_WEBSOCKET_PING_CRON", "0/15 * * * * *")));
            context.refresh();

            assertEquals("0/15 * * * * *", scheduledCron(context));
        }
    }

    @Test
    void disablesScheduledPingWhenSetToZero() {
        try (AnnotationConfigApplicationContext context = schedulingContext()) {
            context.getEnvironment().getPropertySources().addFirst(new SystemEnvironmentPropertySource(
                    "test-environment", Map.of("DH_WEBSOCKET_PING_CRON", "0")));
            context.refresh();

            assertTrue(context.getBean(ScheduledAnnotationBeanPostProcessor.class).getScheduledTasks().isEmpty());
        }
    }

    @Test
    void rejectsInvalidPingCronAtStartup() {
        try (AnnotationConfigApplicationContext context = schedulingContext()) {
            context.getEnvironment().getPropertySources().addFirst(new MapPropertySource(
                    "test-properties", Map.of("dh.websocket.ping.cron", "*/5 * * * *")));

            BeanCreationException failure = assertThrows(BeanCreationException.class, context::refresh);

            assertTrue(failure.getMessage().contains("invalid @Scheduled method 'ping'"), failure.getMessage());
        }
    }

    @Test
    void sendsControlPingOnlyToOpenSessions() throws IOException {
        SessionMonitor monitor = new SessionMonitor();
        WebSocketSession openSession = mock(WebSocketSession.class);
        when(openSession.getId()).thenReturn("open");
        when(openSession.isOpen()).thenReturn(true);
        WebSocketSession closedSession = mock(WebSocketSession.class);
        when(closedSession.getId()).thenReturn("closed");
        monitor.registerSession(openSession);
        monitor.registerSession(closedSession);

        monitor.ping();

        verify(openSession).sendMessage(any(PingMessage.class));
        verify(closedSession, never()).sendMessage(any());
        when(closedSession.isOpen()).thenReturn(true);
        assertNull(monitor.getSession("closed"));
    }

    private static AnnotationConfigApplicationContext schedulingContext() {
        AnnotationConfigApplicationContext context = new AnnotationConfigApplicationContext();
        context.getEnvironment().getPropertySources().remove("systemProperties");
        context.getEnvironment().getPropertySources().remove("systemEnvironment");
        context.register(SchedulingConfiguration.class, SessionMonitor.class);
        context.registerBean(TaskScheduler.class, () -> mock(TaskScheduler.class));
        return context;
    }

    private static String scheduledCron(AnnotationConfigApplicationContext context) {
        Set<ScheduledTask> tasks = context.getBean(ScheduledAnnotationBeanPostProcessor.class).getScheduledTasks();
        assertEquals(1, tasks.size());
        return ((CronTask) tasks.iterator().next().getTask()).getExpression();
    }

    @Configuration(proxyBeanMethods = false)
    @EnableScheduling
    static class SchedulingConfiguration {
    }
}
