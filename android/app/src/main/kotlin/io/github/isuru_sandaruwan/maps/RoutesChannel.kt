package io.github.isuru_sandaruwan.maps

import android.content.Context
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

/**
 * Lets the Dart side ask Mapbox's Navigation SDK for routes. Each route goes
 * back as the JSON text of Mapbox's Directions API.
 */
class RoutesChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "maps/routes")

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
        val from = call.argument<List<Double>>("from")!!
        val to = call.argument<List<Double>>("to")!!
        val heading = call.argument<Double>("heading")
        val exclude = call.argument<List<String>>("exclude")!!
        val options = RouteOptions.builder()
            .applyDefaultNavigationOptions(call.argument<String>("profile")!!)
            .coordinatesList(
                listOf(Point.fromLngLat(from[0], from[1]), Point.fromLngLat(to[0], to[1])),
            )
            .alternatives(call.argument<Boolean>("alternatives")!!)
            .language("en")
        // Keeps a new route from starting with a U-turn while moving.
        if (heading != null) {
            options.bearingsList(
                listOf(Bearing.builder().angle(heading).degrees(60.0).build(), null),
            )
        }
        if (exclude.isNotEmpty()) options.excludeList(exclude)

        navigation().requestRoutes(
            options.build(),
            object : NavigationRouterCallback {
                override fun onRoutesReady(routes: List<NavigationRoute>, routerOrigin: String) =
                    result.success(routes.map { it.directionsRoute.toJson() })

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
        MapboxNavigationProvider.destroy()
    }
}
