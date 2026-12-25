package io.github.isuru_sandaruwan.maps

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.mapbox.api.directions.v5.DirectionsCriteria
import com.mapbox.api.directions.v5.models.Bearing
import com.mapbox.api.directions.v5.models.RouteOptions
import com.mapbox.geojson.Point
import com.mapbox.navigation.base.extensions.applyDefaultNavigationOptions
import com.mapbox.navigation.base.options.NavigationOptions
import com.mapbox.navigation.base.route.NavigationRoute
import com.mapbox.navigation.base.route.NavigationRouterCallback
import com.mapbox.navigation.base.route.RouterFailure
import com.mapbox.navigation.core.MapboxNavigation
import com.mapbox.navigation.core.MapboxNavigationProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Lets the Dart side ask Mapbox's Navigation SDK for routes. Each route goes
 * back as the JSON text of Mapbox's Directions API.
 */
class RoutesChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "maps/routes")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "routes") {
                try {
                    request(call, result)
                } catch (e: Exception) {
                    result.error("UNKNOWN_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    // Made on first use, because it needs the key that Dart sets first.
    private fun navigation(): MapboxNavigation =
        if (MapboxNavigationProvider.isCreated()) {
            MapboxNavigationProvider.retrieve()
        } else {
            MapboxNavigationProvider.create(NavigationOptions.Builder(context).build())
        }

    private fun request(call: MethodCall, result: MethodChannel.Result) {
        val points = call.argument<List<List<Double>>>("points")!!
        val stops = call.argument<List<Int>>("stops")
        val clearAhead = call.argument<Double>("clearAhead")
        val heading = call.argument<Double>("heading")
        val exclude = call.argument<List<String>>("exclude")!!
        val profile = call.argument<String>("profile")!!
        val options = RouteOptions.builder()
            .applyDefaultNavigationOptions(profile)
            .coordinatesList(points.map { Point.fromLngLat(it[0], it[1]) })
            .alternatives(call.argument<Boolean>("alternatives")!!)
            .language("en")
        // The default asks for traffic only as numbers. Ask for the words too.
        if (profile == DirectionsCriteria.PROFILE_DRIVING_TRAFFIC) {
            options.annotationsList(
                listOf(
                    DirectionsCriteria.ANNOTATION_CONGESTION,
                    DirectionsCriteria.ANNOTATION_CONGESTION_NUMERIC,
                    DirectionsCriteria.ANNOTATION_MAXSPEED,
                    DirectionsCriteria.ANNOTATION_CLOSURE,
                    DirectionsCriteria.ANNOTATION_SPEED,
                    DirectionsCriteria.ANNOTATION_DURATION,
                    DirectionsCriteria.ANNOTATION_DISTANCE,
                ),
            )
        }
        // Keeps a new route from starting with a U-turn while moving.
        if (heading != null) {
            options.bearingsList(
                listOf(Bearing.builder().angle(heading).degrees(60.0).build()) +
                    List(points.size - 1) { null },
            )
        }
        if (stops != null) options.waypointIndicesList(stops)
        if (clearAhead != null) options.avoidManeuverRadius(clearAhead)
        if (exclude.isNotEmpty()) options.excludeList(exclude)

        navigation().requestRoutes(
            options.build(),
            object : NavigationRouterCallback {
                // Writing long routes as text would hold up the map's movement.
                override fun onRoutesReady(routes: List<NavigationRoute>, routerOrigin: String) {
                    worker.execute {
                        val texts = runCatching { routes.map { it.directionsRoute.toJson() } }
                        main.post {
                            texts.fold(
                                { result.success(it) },
                                { result.error("UNKNOWN_ERROR", it.message, null) },
                            )
                        }
                    }
                }

                override fun onFailure(reasons: List<RouterFailure>, routeOptions: RouteOptions) {
                    val reason = reasons.firstOrNull()
                    result.error(reason?.type ?: "UNKNOWN_ERROR", reason?.message, null)
                }

                override fun onCanceled(routeOptions: RouteOptions, routerOrigin: String) =
                    result.error("CANCELED", null, null)
            },
        )
    }

    fun close() {
        channel.setMethodCallHandler(null)
        worker.shutdown()
        MapboxNavigationProvider.destroy()
    }
}
