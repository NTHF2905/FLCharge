model traffic

global {
	float step <- 1.0 #m;
	string CAR <- "car";
	string EVS <- "elecar";
	graph road_network;
	float lane_width <- 1.0;
	int batter_insufficient <- 0;
	list<point> lost_car_location <- [];
	int vehi_capacity <- 10;
	float electrical_consumption <- 11/60;
	int day_counter <- 1;
	float simulation_hour <- 0.0 update: simulation_hour + step;
	float percent_rush_hour <- 0.7;
	float percent_charge <- 0.7;
	bool proba_charging_night <- flip(percent_charge);
	float proba_charge_home <- 0.3;
	float car_speed <- rnd(50.0,60.0);
	float ele_car_speed <- rnd(40.0,50.0);
	float day_hour <- (day_counter - 1) * 24.0 update: (day_counter - 1) * 24.0;
	float bat_cons_max <- 0.15;
	float bat_cons_min <- 0.1;
	bool half <- true;
	float charging_coef <- 1.5;
	float waiting_coef <- 0.5;
	float distance_coef <- 0.5;	
	int traveled_customer <- 0;
	list<int> CHARGING_RATES <- [250, 180, 150, 60, 30, 11];
	float proba_home <- 0.6;
	float proba_entertainment <- 0.4 * 0.2;
	float proba_eat <- 0.4 * 0.3;
	float proba_work <- 0.4 * 0.5;
	
    list<building> buildings_type_1;
    list<building> buildings_type_2;
    list<building> buildings_type_3;
	
}



species intersection schedules: [] skills: [intersection_skill] {

	aspect base {
		draw circle(10) color: #green;
	}
	//intersection closest_intersection <- intersection closest_to self;	
}

species charging_station {
	intersection closest_intersection <- intersection closest_to self;
	list<elecar> charging_vehicles; // Vehicles currently charging
	list<elecar> waiting_queue; // Queue of vehicles waiting to charge
	int served_customer <- 0;
	float total_waiting_time <- 0.0;
	float total_charging_time <- 0.0;
	float total_distance_travel <- 0.0;
	list<float> travel_periods <- [];
	float convenience_factor <- 0.0;
	float power_consumed <- 0.0;
	int port_250 <- 0;
	int port_180 <- 0;
	int port_150 <- 0;
	int port_60 <- 0;
	int port_30 <- 0;
	int port_11 <- 0;
	string name;
	string Address;
	int vehicle_waited <- 0;
	int vehicle_charged <- 0;


	aspect base {
		draw circle(40) color: #purple;
	}

	int find_available_port {
		map<int, int> port_map <- [
			250::port_250,
			180::port_180,
			150::port_150, 
			60::port_60, 
			30::port_30,  
			11::port_11
		];
		
		loop rate over: CHARGING_RATES {
			if (port_map[rate] > 0) {
				return rate;
			}
		}
		return 0;
	}


	action occupy_port(int rate) {
		switch rate {
			match 250 { port_250 <- port_250 - 1; }
			match 180 { port_180 <- port_180 - 1; }
			match 150 { port_150 <- port_150 - 1; }
			match 60 { port_60 <- port_60 - 1; }
			match 30 { port_30 <- port_30 - 1; }
			match 11 { port_11 <- port_11 - 1; }
		}
	}
	
	action release_port(int rate) {
		switch rate {
			match 250 { port_250 <- port_250 + 1; }
			match 180 { port_180 <- port_180 + 1; }
			match 150 { port_150 <- port_150 + 1; }
			match 60 { port_60 <- port_60 + 1; }
			match 30 { port_30 <- port_30 + 1; }
			match 11 { port_11 <- port_11 + 1; }
		}
	}
	
	action add_to_queue (elecar ev) {
		waiting_queue << ev;
	}

	action process_queue {
		if (!empty(waiting_queue)) {
			elecar next_vehicle <- waiting_queue[0];
			remove next_vehicle from: waiting_queue;
			ask next_vehicle {
				do start_charging;
			}

		}

	}
	
	float get_average_waiting_time {
       return vehicle_waited > 0 ? total_waiting_time / vehicle_waited : 0.0;
    }
    
    float get_average_charging_time {
    	return vehicle_charged > 0 ? total_charging_time / vehicle_charged : 0.0;
    }

    float get_total_distance {
  		total_distance_travel <- sum(travel_periods);
    	return traveled_customer > 0 ? total_distance_travel / traveled_customer : 0.0;
    }
   
//	reflex get_total_distance {
//		if (!empty(travel_periods)){
//			return sum(travel_periods);
//		}
//	}
	
	reflex update_factor {
		convenience_factor <- (charging_coef * total_charging_time) + (waiting_coef * total_waiting_time) + (distance_coef * total_distance_travel);
	}
	
	reflex update_waiting_time {
        if (!empty(waiting_queue)) {
            float current_waiting_time <- length(waiting_queue) * step/60; // Convert to hours
            total_waiting_time <- total_waiting_time + current_waiting_time;
            
            // Update individual vehicle waiting times
            ask waiting_queue {
                waiting_time <- waiting_time + step;
            }
        }
    }
    
    reflex update_power_consumption {
    	if (!empty(charging_vehicles)){
    		float current_charging_time <- length(charging_vehicles) * electrical_consumption;
    		power_consumed <- power_consumed + current_charging_time;}
    }
    
    reflex update_charging_time {
    	if (!empty(charging_vehicles)){
    		float current_charging_time <- length(charging_vehicles) * step/60;
    		total_charging_time <- total_charging_time + current_charging_time;
    		
    		ask charging_vehicles {
    			charging_time <- charging_time + step;
    		}
    	}
    }
	
	bool check_in_queue (vehicle ev) {
		return ev in waiting_queue;
	}

}

species road skills: [road_skill] {
	string type;
	bool chargeroad;
	//	bool oneway;
	//	bool s1_closed;
	//	bool s2_closed;
	int num_lanes <- 4;
	float capacity;
	//	bool closed;
	int nb_vehicles -> length(all_agents);
	float speed_coeff <- 1.0 min: 0.1 update: 1.0 - (nb_vehicles / capacity);

	init {
		if (!chargeroad){
			capacity <- 1 + (num_lanes * shape.perimeter / 3);
			}
	}

}

species vehicle skills: [driving] {
	string type;
	building target;
	building work_place <- one_of(buildings_type_2);
	point shift_pt <- location;
	bool at_home <- true;
	building temp_target <- nil;
	bool is_ev <- false;
	float day_start <- rnd(5.0 + day_hour, 7.0 + day_hour);
	float day_end <- rnd(20.0 + day_hour, 24.0 + day_hour);
	float taxi_end <- rnd(20.0 + day_hour, 24.0 + day_hour);
	building home <- nil;
	bool day_end_time <- true;
	bool day_start_time <- false;
	bool needs_charging <- false;
	bool is_charging <- false;
	bool is_work_car <- false;
	bool is_entertainment_car <- false;
	bool has_lunch <- false;
	bool has_gone_out <- false;
	float wait_until <- -1.0;
	bool wait <- false;
	float entertain_time1 <- rnd(8.0, 11.0);
	float entertain_time2 <- rnd(13.0, 17.0);
	float entertain_time3 <- rnd(18.0, 22.0);
	bool eating <- false;
	image_file my_icon;
	float size <- 10.0;

	


	init {
		proba_respect_priorities <- 0.0;
		proba_respect_stops <- [1.0];
		proba_use_linked_road <- 0.0;
		lane_change_limit <- 2;
		linked_lane_limit <- 0;
		if (home = nil){
			home <- building(location);
		}

	}
//
//	action select_target_path {
//		if (day_start_time){
//			target <- one_of(building);
//			}
//		if (day_end_time){
//			target <- home;
//		}
//		write target.location;
//		write target.closest_intersection;
//		location <- (intersection closest_to self).location;
//		do compute_path graph: road_network target: target.closest_intersection;
//	}
//	
    aspect icon {
		draw my_icon size: 2 * size;
	}

	reflex work_vehicle_behavior when: is_work_car {

    // Morning commute (6h–9h)
    if (day_start_time and target = nil and !needs_charging) {
        target <- work_place; // Workplaces
        do compute_path graph: road_network target: target.closest_intersection;
        wait <- true;
        at_home <- false;
    }
    

    // Lunch break at 12h
    if (simulation_hour >= day_hour + 12 and simulation_hour < day_hour + 13 and has_lunch = false and !needs_charging) {
        if (flip(0.5)) {
            temp_target <- target;
            target <- one_of(buildings_type_3 closest_to self); // Food/entertainment
            has_lunch <- true;
            wait <- false;
            
            do compute_path graph: road_network target: target.closest_intersection;
        } else {
            has_lunch <- true;
        }
    }

    // Return from lunch
    if (has_lunch and final_target = nil and temp_target != nil and !needs_charging) {
	        target <- temp_target;
	        temp_target <- nil;
	        do  compute_path graph: road_network target: target.closest_intersection;
    }
    
    if (wait_until >= 0 and simulation_hour >= wait_until and !needs_charging) {
        has_lunch <- false;
        target <- home;
        at_home <- true;
        wait_until <- -1.0;
        do compute_path graph: road_network target: target.closest_intersection;
        
    }

    // End of day
    if (day_end_time and final_target = nil and not at_home and !needs_charging) {
        if (flip(0.5)) {
            target <- one_of(buildings_type_3); // Go eat out
            wait_until <- simulation_hour + rnd(0.5, 1);
        } else {
            target <- home; // Go home
            at_home <- true;
            has_lunch <- false;
        }
        do compute_path graph: road_network target: target.closest_intersection;
    }

	if (simulation_hour > day_hour + 23.5) {
		target <- nil;
	}
	

	}
		
	reflex entertainment_behavior when: is_entertainment_car {

    // Only act if not already going somewhere
    if (final_target = nil and wait_until < simulation_hour and !needs_charging) {
        // Time windows: morning, afternoon, evening
        if ((simulation_hour >= entertain_time1 and simulation_hour <= entertain_time1 + step/60 ) or 
            (simulation_hour >= entertain_time2 and simulation_hour < 17.0 and not eating) or 
            (simulation_hour >= entertain_time3 and simulation_hour <= entertain_time3 + step/60)) {

            if (flip(0.5)) {
                target <- one_of(buildings_type_3);
                do compute_path graph: road_network target: target.closest_intersection;
                wait_until <- simulation_hour + rnd(1, 3); // wait 1–3 hours
            }

        // Lunchtime
        } else if (simulation_hour >= day_hour + 12 and simulation_hour < day_hour + 13) {
            if (flip(0.5)) {
                target <- one_of(buildings_type_3 closest_to self); // go out to eat
                do compute_path graph: road_network target: target.closest_intersection;
                wait_until <- simulation_hour + rnd(0.5, 1.5);
                eating <- true;
            }
        }
    }
	if (simulation_hour > day_hour + 13) {
		eating <- false;
	}
    // Go home after waiting
    if (wait_until >= 0 and simulation_hour >= wait_until and final_target = nil and !needs_charging) {
        target <- home;
        do compute_path graph: road_network target: home.closest_intersection;
        wait_until <- -1.0;
    }
}
		
	reflex update_schedule {
		if (simulation_hour > day_start and day_start_time = false){
			day_start_time <- true;
			day_end_time <- false;
			}
		if (simulation_hour > day_end and day_end_time = false) {
			day_end_time <- true;
			day_start_time <- false;
		}
	}

	reflex move when: final_target != nil {
		do drive;
		if (final_target = nil) {
			do unregister;
		} else {
			shift_pt <- compute_position();
		}

	}
	
	
	
	point compute_position {
		if (current_road != nil) {
			float dist <- (road(current_road).num_lanes - lowest_lane - mean(range(num_lanes_occupied - 1)) - 0.5) * lane_width;
			if violating_oneway {
				dist <- -dist;
			}

			return location + {cos(heading + 90) * dist / 10, sin(heading + 90) * dist / 10};
		} else {
			return {0, 0};
		}

	}

}

species car parent: vehicle {
	float vehicle_length <- rnd(4.0, 5.0) #m;
	int num_lanes_occupied <- 1;
	float max_speed <- car_speed #km / #h;

	image_file my_icon <- image_file("../includes/car.png");

}

species rush_hour_car parent: car {
	float vehicle_length <- rnd(4.0, 5.0) #m;
	int num_lanes_occupied <- 1;
	float max_speed <- car_speed #km / #h;
	image_file my_icon <- image_file("../includes/car.png");

	reflex choose_path when: final_target = nil and !needs_charging and day_start_time{
			do select_target_path;	
		}
	
		reflex entertainment_behavior when: is_entertainment_car {}
		reflex work_vehicle_behavior when: is_work_car {}
	
		action select_target_path {
			if temp_target = nil {
				target <- one_of(building);
			} else {
				target <- temp_target;
				temp_target <- nil;
			}
			
	//		if day_end_time {
	//			temp_target <- target;
	//			target <- home;
	//		}
	
			write target.location;	
			write target.closest_intersection;
			location <- (intersection closest_to self).location;
			do compute_path graph: road_network target: target.closest_intersection;
		}
		
		reflex go_home when: (day_end_time) {
			target <- home;
			do compute_path graph: road_network target: target.closest_intersection;
		}
	
	
}

species rush_hour_private parent: taxi_ev{
	float vehicle_length <- rnd(4.0, 5.0) #m;
	int num_lanes_occupied <- 1;
	float max_speed <- ele_car_speed #km / #h;
	float battery_level <- float(35,40);
	image_file my_icon <- image_file("../includes/vinfast.png");

	reflex choose_path when: final_target = nil and !needs_charging and day_start_time{
		do select_target_path;	
	}

	reflex entertainment_behavior when: is_entertainment_car {}
	reflex work_vehicle_behavior when: is_work_car {}

	action select_target_path {
		if temp_target = nil {
			target <- one_of(building);
		} else {
			target <- temp_target;
			temp_target <- nil;
		}
		
//		if day_end_time {
//			temp_target <- target;
//			target <- home;
//		}

		write target.location;	
		write target.closest_intersection;
		location <- (intersection closest_to self).location;
		do compute_path graph: road_network target: target.closest_intersection;
	}
	
	reflex go_home when: (day_end_time) {
		target <- home;
		do compute_path graph: road_network target: target.closest_intersection;
	}
	
}

species rush_hour_taxi parent: taxi_ev {
	float vehicle_length <- rnd(4.0, 5.0) #m;
	int num_lanes_occupied <- 1;
	float max_speed <- ele_car_speed #km / #h;
	float battery_level <- float(35,40);
	
	image_file my_icon <- image_file("../includes/xanhsm.png");

	reflex choose_path when: final_target = nil and !needs_charging and day_start_time{
		do select_target_path;	
	}

	reflex entertainment_behavior when: is_entertainment_car {}
	reflex work_vehicle_behavior when: is_work_car {}

	action select_target_path {
		if temp_target = nil {
			target <- one_of(building);
		} else {
			target <- temp_target;
			temp_target <- nil;
		}
		
//		if day_end_time {
//			temp_target <- target;
//			target <- home;
//		}

		write target.location;	
		write target.closest_intersection;
		location <- (intersection closest_to self).location;
		do compute_path graph: road_network target: target.closest_intersection;
	}
	
	reflex go_home when: (day_end_time) {
		target <- home;
		do compute_path graph: road_network target: target.closest_intersection;
	}
	
}

//species entertainment_car parent: taxi_ev {
//	float vehicle_length <- rnd(4.0, 5.0) #m;
//	int num_lanes_occupied <- 1;
//	float max_speed <- ele_car_speed #km / #h;
//	float battery_level <- float(rnd(40, 60));	
//}
//
//species work_car parent: taxi_ev {
//	float vehicle_length <- rnd(4.0, 5.0) #m;
//	int num_lanes_occupied <- 1;
//	float max_speed <- ele_car_speed #km / #h;
//	float battery_level <- float(rnd(40, 60));
//}

species elecar parent: vehicle {
	float vehicle_length <- float(rnd(4.0, 5.0)) #m;
	int num_lanes_occupied <- 1;
	float max_speed <- ele_car_speed #km / #h;
	charging_station current_station <- nil;
	list<charging_station> all_stations;
	point target_station;
	float battery_level <- float(rnd(40, 100));
	int charge_rate <- 0;
	float waiting_time <- 0.0;
	float charging_time <- 0.0;
	float total_distance <- 0.0;
	point new;
	bool charge_home <- false;
	float max_waiting_time <- 30.0;


	//reflex check_battery when: battery_level < 30 and needs_charging = false{
	reflex cease when: battery_level <= 0 and not is_charging {
		lost_car_location << self.location;
		batter_insufficient <- batter_insufficient + 1;
		do die;
	}
	
    action find_alternative_station {
        waiting_time <- 0.0;
        do select_charging_station;
    }
    	
	reflex calculate_distance_travel when: !is_charging and needs_charging and not charge_home{
		if current_target != nil{
			if distance_to_current_target = 0.0 {
				new <- current_target.location;
			}
				
			if new != current_target.location {
				new <- current_target.location;
				total_distance <- total_distance + distance_to_current_target;
			}
			
			if total_distance = 0.0 {
				total_distance <- total_distance + distance_to_current_target;
			}
		
		}
	}
	

	reflex move when: final_target != nil and battery_level > 0.0 {
		if (!is_charging) {
			do drive;
			// Check if need charging
			if (battery_level < 30.0 and current_station = nil) {
				needs_charging <- true;
				do select_charging_station;
			}
			// Try to start charging if near station
			//            if (current_station != nil and final_target) {
			//                do start_charging;
			//            }
			shift_pt <- compute_position();
		}

	}
	

	action select_charging_station {
		temp_target <- target;
		current_station <- all_stations with_min_of (each distance_to self);
//		charging_station closest_charge <- charging_station closest_to current_station.location;
		if (current_station != nil) {
			do compute_path graph: road_network target: current_station.closest_intersection;
			write current_station.closest_intersection;
		} else {
			write ""+self+" khong tim thay charging station";
		}

	}

	reflex charge when: current_station != nil and final_target = nil and !is_charging {
		temp_target <- target;
		do start_charging;
	}

	action start_charging {
		if current_station != nil{
		ask current_station{
			travel_periods << myself.total_distance;
			total_distance_travel <- sum(travel_periods);
			}
		}
		total_distance <- 0.0;
		waiting_time <- 0.0;
		traveled_customer <- traveled_customer + 1;
		int port_rate <- current_station.find_available_port();
		
		if (port_rate > 0) {
				is_charging <- true;
				charge_rate <- port_rate;
				if current_station != nil{
					ask current_station {
						charging_vehicles << myself;
						vehicle_charged <- vehicle_charged + 1;
						do occupy_port(port_rate);
			
			
			
			
			
//			if (length(charging_vehicles) < vehi_capacity) {
//				charging_vehicles << myself;
//				vehicle_charged <- vehicle_charged + 1;
//				ask myself {
//					is_charging <- true;
//				}
//
//			} else {
//				do add_to_queue(myself);
//				vehicle_waited <- vehicle_waited + 1;
//			}
			
			}
			
			}
			
			}
		else {
			if current_station != nil{
				ask current_station{
					if !check_in_queue(myself){
						do add_to_queue(myself);	
						vehicle_waited <- vehicle_waited + 1;
					}
				}
			}		
			
			}

	}
	
	reflex charge_at_home when: day_end_time and final_target = nil and !needs_charging and battery_level < 100 {
		if (charge_home = false) {	
			if (battery_level < 90) {
				charge_home <- flip(proba_charge_home);
			}
			if (battery_level < 50) {
				charge_home <- true;
			}
			
		}
	}
	
	
	reflex day_end_charge when: charge_home = true {
		is_charging <- true;	
		if (battery_level >= 100.0) {
			is_charging <- false;
			charge_home <- false;
		}
		if (day_start_time) {
			is_charging <- false;
			charge_home <- false;
		}
			
	}
	
	reflex charging when: is_charging {
		battery_level <- min(100.0, battery_level + charge_rate / 100);
		if (battery_level >= 100.0 and !charge_home) {
			do stop_charging;
		}

	}

	action stop_charging {
		charging_time <- 0.0;
		is_charging <- false;
		needs_charging <- false;
		if current_station != nil {
		ask current_station {
			do release_port(myself.charge_rate);
			remove myself from: charging_vehicles;
			do process_queue();
			served_customer <- served_customer + 1;
			write myself.location + served_customer;
			}
		}
		charge_rate <- 0;
		current_station <- nil;
		if (day_end_time) {
			do compute_path graph: road_network target: home.closest_intersection;
		}
	}

	//   reflex charge when: target_station != nil and location = target_station.location and needs_charging {
	//    	 if (!charging) {
	//            // Notify the station of arrival
	//            ask target_station {
	//                // do handle_arrival(self);
	//            } 
	//        	}
	//        if (charging) {
	//            // Charge the battery
	//            battery_level <- min(battery_level + charge_rate, 100);  
	//            
	//            if (battery_level = 100) {
	//                // Charging complete
	//                needs_charging <- false;                         
	//                target_station <- nil;                          
	//                charging <- false;
	//
	//                // Notify the station of departure
	//                ask target_station {
	//                   // do handle_departure(self);
	//                }
	//
	//                do select_target_path;                           
	//        }
	//    	}
	//    
	//    }

	reflex consume_battery when: battery_level > 0.0 and is_charging = false and day_start_time and final_target != nil{
		battery_level <- max(battery_level - rnd(bat_cons_min, bat_cons_max), 0); // Tăng giảm SoC trên 1 phút
	}

}

species private_ev parent: elecar {
//	building home_location <- one_of(building);
//
//    reflex choose_random_target when: at_home {
//        target <- one_of(building); 
//        at_home <- false;
//        do compute_path graph: road_network target: target;  
//  	}
	image_file my_icon <- image_file("../includes/vinfast.png");

}

species taxi_ev parent: elecar {
	image_file my_icon <- image_file("../includes/xanhsm.png");

	reflex choose_path when: final_target = nil and !needs_charging and day_start_time{
		do select_target_path;	
	}

	reflex entertainment_behavior when: is_entertainment_car {}
	reflex work_vehicle_behavior when: is_work_car {}

	action select_target_path {
		if temp_target = nil {
			target <- one_of(building);
		} else {
			target <- temp_target;
			temp_target <- nil;
		}
		
//		if day_end_time {
//			temp_target <- target;
//			target <- home;
//		}

		write target.location;	
		write target.closest_intersection;
		location <- (intersection closest_to self).location;
		do compute_path graph: road_network target: target.closest_intersection;
	}
	
	reflex go_home when: (day_end_time) {
		target <- home;
		do compute_path graph: road_network target: target.closest_intersection;
	}
}


species building schedules: [] {
	intersection closest_intersection <- intersection closest_to self.location;
	string type;
	int pollution_index;
	rgb color_outer_building;
	int build_type;
}