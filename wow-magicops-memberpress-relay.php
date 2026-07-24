<?php
/**
 * Plugin Name:       WoW MagicOps — MemberPress Webhook Relay
 * Plugin URI:        https://my.worldofwalt.com
 * Description:       Receives MemberPress webhooks on WordPress and relays them to MagicOps with X-MagicOps-Webhook-Secret (ADR-0041 Phase B). Keeps the shared secret out of MemberPress webhook URLs.
 * Version:           1.0.0
 * Requires at least: 5.8
 * Requires PHP:      7.4
 * Author:            World of Walt / MagicOps
 * License:           GPL-2.0-or-later
 * Text Domain:       wow-magicops-memberpress-relay
 *
 * wp-config.php (required):
 *   define('MAGICOPS_BASE_URL', 'https://my.worldofwalt.com');
 *   define('MAGICOPS_MEMBERPRESS_WEBHOOK_SECRET', '<same as MagicOps MEMBERPRESS_WEBHOOK_SECRET>');
 *
 * Optional (recommended — gate the relay endpoint):
 *   define('MAGICOPS_MP_RELAY_TOKEN', '<random uuid; not the MagicOps secret>');
 *
 * MemberPress → Developer → Webhooks URL (no ?secret=):
 *   Without relay token: https://worldofwalt.com/wp-json/wow-magicops/v1/memberpress-webhook
 *   With relay token:    https://worldofwalt.com/wp-json/wow-magicops/v1/memberpress-webhook/<MAGICOPS_MP_RELAY_TOKEN>
 */

if ( ! defined( 'ABSPATH' ) ) {
	exit;
}

final class WoW_MagicOps_MemberPress_Relay {

	const NS              = 'wow-magicops/v1';
	const ROUTE           = '/memberpress-webhook';
	const SECRET_HEADER   = 'X-MagicOps-Webhook-Secret';
	const HTTP_TIMEOUT    = 15;

	public static function init() {
		add_action( 'rest_api_init', array( __CLASS__, 'register_routes' ) );
	}

	public static function register_routes() {
		register_rest_route(
			self::NS,
			self::ROUTE . '(?:/(?P<relay_token>[a-zA-Z0-9_-]+))?',
			array(
				'methods'             => 'POST',
				'callback'            => array( __CLASS__, 'handle_webhook' ),
				'permission_callback' => '__return_true',
			)
		);
	}

	private static function base_url() {
		return defined( 'MAGICOPS_BASE_URL' ) ? untrailingslashit( MAGICOPS_BASE_URL ) : '';
	}

	private static function webhook_secret() {
		return defined( 'MAGICOPS_MEMBERPRESS_WEBHOOK_SECRET' )
			? (string) MAGICOPS_MEMBERPRESS_WEBHOOK_SECRET
			: '';
	}

	private static function relay_token() {
		return defined( 'MAGICOPS_MP_RELAY_TOKEN' ) ? (string) MAGICOPS_MP_RELAY_TOKEN : '';
	}

	private static function relay_token_ok( $provided ) {
		$expected = self::relay_token();
		if ( $expected === '' ) {
			return true;
		}
		return is_string( $provided ) && hash_equals( $expected, $provided );
	}

	/** @param WP_REST_Request $request */
	public static function handle_webhook( $request ) {
		if ( ! self::base_url() || ! self::webhook_secret() ) {
			return new WP_REST_Response(
				array( 'error' => 'Relay not configured (MAGICOPS_BASE_URL / MAGICOPS_MEMBERPRESS_WEBHOOK_SECRET)' ),
				500
			);
		}

		if ( ! self::relay_token_ok( $request->get_param( 'relay_token' ) ) ) {
			return new WP_REST_Response( array( 'error' => 'Unauthorized' ), 401 );
		}

		$raw = $request->get_body();
		if ( $raw === '' ) {
			return new WP_REST_Response( array( 'error' => 'Empty body' ), 400 );
		}

		$target = self::base_url() . '/api/webhooks/memberpress';
		$response = wp_remote_post(
			$target,
			array(
				'timeout' => self::HTTP_TIMEOUT,
				'headers' => array(
					'Content-Type'              => 'application/json',
					self::SECRET_HEADER         => self::webhook_secret(),
				),
				'body'    => $raw,
			)
		);

		if ( is_wp_error( $response ) ) {
			error_log( '[wow-magicops-memberpress-relay] forward failed: ' . $response->get_error_message() );
			return new WP_REST_Response( array( 'error' => 'Forward failed' ), 502 );
		}

		$code = (int) wp_remote_retrieve_response_code( $response );
		$body = wp_remote_retrieve_body( $response );

		return new WP_REST_Response(
			$body !== '' ? json_decode( $body, true ) : array( 'status' => 'forwarded' ),
			$code > 0 ? $code : 502
		);
	}
}

WoW_MagicOps_MemberPress_Relay::init();
