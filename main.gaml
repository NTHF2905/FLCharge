model main

import "Traffic.gaml"

global {
	int charging_stations <- 0;

	action clear_data {
	// Remove all roads
		ask road {
			do die;
		}
		// Remove all cars
		ask car {
			do die;
		}
		// Remove all electric vehicles
		ask private_ev {
			do die;
		}

		ask taxi_ev {
			do die;
		}
		// Remove all charging stations
		ask charging_station {
			do die;
		}
		// Reset global variables
		open_roads <- []; // Clear the list of open roads
		road_network <- nil; // Clear the road network graph
		write "All data cleared.";
	}

	list<road> open_roads;
	float player_size_GAMA <- 20.0;
	//geometry shape <- envelope(resources_dir + "output_shapefile.shp");
	//geometry form <- envelope(resources_dir + "output_shapefile.shp");
	string images_dir <- "../images/";
	list<rgb> pal <- palette([#green, #yellow, #orange, #red]);
	map<rgb, string> legends <- [color_car::"Cars", color_road::"Roads", color_lake::"Rivers & Lakes", color_private::"Private EVs"];
	rgb color_car <- #red;
	rgb color_private <- #yellow;
	rgb color_taxi <- #cyan;
	rgb color_road <- #black;
	rgb color_lake <- rgb(165, 199, 238, 255);
	rgb color_inner_building <- rgb(100, 100, 100);
//	rgb color_outer_building <- #black;
	rgb color_charging_station <- #yellow; // Example for charging stations
	float rush_hour_start1 <- 5.5 + day_hour update: 5.5 + day_hour;
	float rush_hour_start2 <- 17.0 + day_hour update: 17.0 + day_hour;
	
	float rush_hour_end1 <- 7.5 + day_hour update: 7.5 + day_hour;
	float rush_hour_end2 <- 20.0 + day_hour update: 20.0 + day_hour;
	
	list <vehicle> entertain_car <- [];
	bool rush <- false;
	bool rush_end <- false;
	list <vehicle> rush_vehi <- [];
	list <vehicle> charge_rush_vehi <- [];
	float end_start <- 0.0;
	int i <- 0;
	bool otherhalf <- true;
	bool have_rush <- true;
	list<int> CHARGING_RATES <- [250, 180, 150, 60, 30, 11];

	// Initialization
	string csv_file_path <- "../includes/accumulate_properties.csv";
	list <charging_station> all_stations <- [];
	list <int> served_pep <- [];
	string resources_dir <- "../includes/";
	shape_file buildings_shape_file <- shape_file(resources_dir + "Middle.shp");
	shape_file add_buildings_shape_file <- shape_file(resources_dir + "final.shp");
	shape_file top_buildings_shape_file <- shape_file(resources_dir + "Part1.shp");
	shape_file bottom_buildings_shape_file <- shape_file(resources_dir + "Part2.shp");

	
	geometry shape <- envelope(buildings_shape_file);
	int cars <- 3000;
	int elecars <- 1732;
	int taxis <- 1138;
	int working_car <- elecars * 0.3;
	int privates <- elecars - taxis;
	int rush_cars <- cars * 0.5;
	int ev_rush <- elecars * 0.5;
	int working_rush <- working_car * 0.3;
	int rush_taxis <- taxis * 0.5;
	int rush_privates <- ev_rush - rush_taxis;
	int total_rush <- rush_taxis + rush_privates + rush_cars;
	
	int motos <- 0;


	init {
	// Load roads
		do clear_data;
		write "Simulation Start";
		create road from: shape_file(resources_dir + "line.shp");
		loop r over: road {
			create road with: (shape: polyline(reverse(r.shape.points)), name: r.name, type: r.type, chargeroad: r.chargeroad);
		}
		loop r over: road {
			if (r.chargeroad){
				write r.name;
			}	}
			
		string headers <- "Day,Station_Name,Charging_Time,Average_Waiting_Time,Distance_Travel,Power_Consumed\n";
		save headers to: csv_file_path format: "text";
		

		create building from: shape_file(buildings_shape_file);
		create building from: shape_file(add_buildings_shape_file);
		create building from: shape_file(top_buildings_shape_file);
		create building from: shape_file(bottom_buildings_shape_file);

		loop b over: building {
			create building with: (build_type: b.build_type);
		}
		


		ask road {
			agent ag <- building closest_to self;
			float dist <- ag = nil ? 8.0 : max(min(ag distance_to self - 5.0, 8.0), 2.0);
			if (!chargeroad){
			num_lanes <- int(dist / lane_width);}
			
			capacity <- 1 + (num_lanes * shape.perimeter / 3);
		}
		
//		list<building> shuffled_buildings <- shuffle(building);
//		int total <- length(shuffled_buildings);
//		int per_type <- total div 3;
//		int remainder <- total mod 3;
//		
//		loop j from: 0 to: total - 1 {
//		  building b <- shuffled_buildings[j];
//		  if (j < per_type) {
//		    b.build_type <- 1;
//		  } else if (j < 2 * per_type) {
//		    b.build_type <- 2;
//		  } else {
//		    b.build_type <- 3;
//		  }	
//		}
//		
//		// Handle any remaining buildings due to division remainder
//		if (remainder > 0) {
//	  loop j from: 0 to: remainder - 1 {
//	    shuffled_buildings[total - 1 - j].build_type <- 1 + (j mod 3); // distribute leftovers
//	  }
//	}
		
		loop b over: building {
			b.color_outer_building <- b.build_type = 1 ? #blue : (b.build_type = 2 ? #green : #gray);
		}


    
		open_roads <- list(road);
		do create_all_station_list;
		do update_road(0);
		write "intersection " + length(intersection);
		//write "Số lượng charging_station đã đọc: " + length(charging_station);
		//		loop r over: charging_station{
		//			write "type: " + r.closest_intersection;		
		//		}
		//		ask charging_station{
		//			closest_intersection <- intersection closest_to self;
		//		}
		//		loop r over: charging_station{
		//			r.closest_intersection <- intersection closest_to r;
		//			//write "type: " + r.closest_intersection.location;
		//		}
		
		loop b over: building{
			if (b.build_type = 1){
				buildings_type_1 << b;
			}
			else if (b.build_type = 2){
				buildings_type_2 << b;
			}
			else {
				buildings_type_3 << b;
			}
		}
		
		do update_car_population(cars);
//		do update_EV_population(percents);
		do update_taxi_population(taxis);
		do update_private_population(privates);
		
		loop c over: car {
			c.is_entertainment_car <- flip(0.3) ? true : false;
			if c.is_entertainment_car = false {
				c.is_work_car <- true;
			}
//			if (flip(0.3) and length(entertain_car) < 0.3 * length(vehicle)){
//				entertain_car << c;
//				c.is_entertainment_car <- true;
//			}
//			else {
//				c.is_work_car <- true;
//			}	
		}
		
		loop c over: private_ev {
			c.is_entertainment_car <- flip(0.3) ? true : false;
			if c.is_entertainment_car = false {
				c.is_work_car <- true;
			}
		}
		// Update populations
		



		//		loop r over: charging_station{
		//			write "type: " + r.closest_intersection.location;		
		//		}

		//		loop r over: charging_station{
		//			write "type: " + r.closest_intersection.location;		
		//		}
		//		ask agents of_generic_species vehicle {
		//			do select_target_path;
		//		} 

	}

	//	action update_elecar_population (int new_number) {
	//		int delta <- length(elecar) - new_number;
	//		if (delta > 0) {
	//			ask delta among elecar {
	//				do unregister;
	//				do die;
	//			}
	//		} else if (delta < 0) {
	//			create elecar number: -delta;
	//		}
	//	}
	//	action update_motorbike_population (int new_number) {
	//		int delta <- length(motorbike) - new_number;
	//		if (delta > 0) {
	//			ask delta among motorbike {
	//				do unregister;
	//				do die;
	//			}
	//
	//		} else if (delta < 0) {
	//			create motorbike number: -delta;
	//		}
	//
	//	}

//    reflex update_schedule {
//		if (simulation_hour > day_start and day_start_time = false){
//			day_start_time <- true;
//			day_end_time <- false;
//			}
//		if (simulation_hour > day_end and day_end_time = false) {
//			day_end_time <- true;
//			day_start_time <- false;
//		}
//	}
	
	
	reflex export_daily_statistics when: simulation_hour >= (day_counter * 24) {
        // Prepare data for all stations
	        loop station over: all_stations {
	            // Get statistics
	            float avg_waiting_time <- station.get_average_waiting_time();
	            float vehicles_charging_time <- station.get_average_charging_time();
	            float vehicles_distance_travel <- station.total_distance_travel;
	            float station_power_consumed <- station.power_consumed;
	            string station_name <- station.name;
	            
	            // Create CSV line
	            string line <- ""+day_counter+","+station_name+","+vehicles_charging_time+","+avg_waiting_time+","+vehicles_distance_travel+","+station_power_consumed+"\n";
	            
	            // Append to CSV file
	            save line to: csv_file_path format: 'text' rewrite: false;
	            
	            // Reset station counters for next day
//	            ask station {
//	                total_waiting_time <- 0.0;
//	                total_charging_time <- 0.0;
//					total_distance_travel <- 0.0;	                
//	                power_consumed <- 0.0;
//	            }
	        }
//	        export file: "output/map_%step%.png" type: png display: "Chart";
	        // Increment day counter
	        day_counter <- day_counter + 1;
	        do clear();
    }
    
//    reflex do_pause when: day_counter = 2{
//    	do pause;
//    }
    
	reflex update_half when: half = false and simulation_hour > day_hour + 1.0 and simulation_hour < day_hour + 2.0{
		half <- true;
		loop vehi over: list(car){
			vehi.day_start <- rnd(5.0 + day_hour, 7.5 + day_hour);
			vehi.day_end <- rnd(20.0 + day_hour, 24.0 + day_hour);}
		loop vehi over: list(taxi_ev){
			vehi.day_start <- rnd(5.0 + day_hour, 7.5 + day_hour);
			vehi.day_end <- rnd(20.0 + day_hour, 24.0 + day_hour);}
		loop vehi over: list(private_ev){
			vehi.day_start <- rnd(5.0 + day_hour, 7.5 + day_hour);
			vehi.day_end <- rnd(20.0 + day_hour, 24.0 + day_hour);
		}		
	}
    

	
	action update_car_population (int new_number) {
		int delta <- length(car) - new_number;
		if (delta > 0) {
			ask delta among car {
				do unregister;
				do die;
			}

		} else if (delta < 0) {
			create car number: -delta with: [location::one_of(buildings_type_1).location];
		}

	}
	
	action update_rush_car_population (int new_number) {
			create rush_hour_car number: new_number with: [location::one_of(buildings_type_1).location];

	}
	action create_all_station_list {
			create charging_station from: shape_file(resources_dir + "temporary_cs.shp") with: [
				name::string(read("temp_name")),
				Address::string(read("Name")),
				port_250::int(read("Port_250KW")),
				port_180::int(read("Port_180KW")),
	            port_150::int(read("Port_150KW")),
	            port_60::int(read("Port_60KW")),
	            port_30::int(read("Port_30KW")),
	            port_11::int(read("Port_11KW"))
			];
		loop cs over: list(charging_station) {
			if (cs.port_250>0 or cs.port_180>0 or cs.port_150>0 or cs.port_60 >0 or cs.port_30 >0 or cs.port_11 >0)
			{add cs to: all_stations;}
		}
	}
	
	reflex update_rush {
		if (simulation_hour > rush_hour_start1 and rush = false and half){
			rush <- true;	
			rush_end <- false;
			rush_vehi <- [];
			charge_rush_vehi <- [];
		}

		if (simulation_hour > rush_hour_start2 and rush = false and otherhalf){
			rush_end <- false;
			rush_vehi <- [];
			rush <- true;	
		}
		
		if (simulation_hour > rush_hour_end1 and rush = true and half){
			rush_end <- true;
			half <- false;
			i <- 0;
			otherhalf <- true;
			rush <- false;
		}
		
		if (simulation_hour > rush_hour_end2 and rush = true){
			otherhalf <- false;
			rush <- false;
			rush_end <- true;
			i <- 0;
			
		}	
	}
	
	reflex rush_hour when: rush and have_rush{
		end_start <- 0.0;
		if (length(rush_vehi) < total_rush){
			write 'ok';
			do update_rush_car_population(rush_cars);
			do update_rush_taxi_population(rush_taxis);
			do update_rush_private_population(rush_privates);
			loop vehi over: list(rush_hour_car){
				rush_vehi << vehi;
			}
			loop vehi over: list(rush_hour_private){
				rush_vehi << vehi;
			}
			loop vehi over: list(rush_hour_taxi){
				rush_vehi << vehi;
			}
		}		
	
	}
	
	reflex rush_hour_end when: rush_end {
		if (end_start = 0.0) {
			end_start <- simulation_hour;
			end_start <- end_start + step/30;
		}
		if (simulation_hour > end_start and i < length(rush_vehi)){
			if (length(rush_vehi) != 0){
					if (not dead(rush_vehi[i]) and rush_vehi[i].needs_charging){
						charge_rush_vehi << rush_vehi[i];
					}	
					else {
					ask rush_vehi[i]{
						do die;}
					}
					i <- i + 1;
					end_start <- end_start + step/30;
					
					
			}
		write rush_vehi;
		
		}
		
		}
	
	action clear {
		int s <- 0;
		if (length(charge_rush_vehi) != 0 and s < length(charge_rush_vehi)) {
			ask charge_rush_vehi[s]{
				do die;}
			s <- s + 1;
		}
	}
	
	
	action getting_served_customer {
		loop station over: list(all_stations){
			add station.served_customer to: served_pep;
				 
			}
		}
	
	action update_taxi_population (int new_number) {
		int delta <- length(taxi_ev) - new_number;
		if (delta > 0) {
			ask delta among taxi_ev {
				do unregister;
				do die;
			}

		} else if (delta < 0) {
			create taxi_ev number: -delta with: [all_stations::all_stations, location::one_of(buildings_type_1).location];
		}

	}
	action update_private_population (int new_number) {
		int delta <- length(private_ev) - new_number;
		if (delta > 0) {
			ask delta among private_ev {
				do unregister;
				do die;
			}

		} else if (delta < 0) {
			create private_ev number: -delta with: (all_stations::all_stations, location::one_of(buildings_type_1).location)  ;
		}

	}
	
	action update_rush_private_population (int new_number) {
			create rush_hour_private number: new_number with: (all_stations::all_stations, location::one_of(buildings_type_1).location)  ;

	}

	action update_rush_taxi_population (int new_number) {

			create rush_hour_taxi number: new_number with: (all_stations::all_stations, location::one_of(buildings_type_1).location)  ;

	}

	
	action update_road (int scenario) {
		ask building {
			closest_intersection <- nil;
		}

		ask charging_station {
			closest_intersection <- nil;
		}

		ask intersection {
			do die;
		}

		graph g <- as_edge_graph(open_roads);
		loop pt over: g.vertices {
			create intersection with: (shape: pt);
		}

		ask building {
			closest_intersection <- intersection closest_to self;
		}

		ask agents of_generic_species charging_station {
			closest_intersection <- intersection closest_to self;
		}
		//		ask charging_station  {
		//			closest_intersection <- intersection closest_to self;
		//		}
		ask road {
			vehicle_ordering <- nil;
		}
		
			
		ask road {
			if (chargeroad){
				capacity <- 10000.0;
				num_lanes <- 10000;
				
			}
		}
		//build the graph from the roads and intersections
		road_network <- as_driving_graph(open_roads, intersection) with_shortest_path_algorithm #FloydWarshall;
		//geometry road_geometry <- union(open_roads accumulate (each.shape));
		ask agents of_generic_species vehicle {
		}
		 }
		  }


experiment "Run me" type: gui{
	float maximum_cycle_duration <- 0.2;
	
	parameter "Cars" category: "Param" var: cars slider: true min: 0 max: 2000 {
		ask world {
			do update_car_population(cars);
		}

	}

	parameter "ElectricVehi" category: "Param" var: elecars slider: true min: 0 max: 2000 {
		ask world {
		do update_taxi_population(taxis);
		do update_private_population(privates);
		}

	}
	
	parameter "ChargingPort" category: "Param" var: vehi_capacity slider: true min: 0 max: 50 {
	}
	
	parameter "% Charge_Night For Taxi" category: "Param" var: percent_charge slider: true min: 0.0 max: 1.0 {
	}
	
	parameter "% Charge_Home for Private" category: "Param" var: proba_charge_home slider: true min: 0.0 max: 1.0 {
	}
	parameter "Car Speed" category: "Speed" var: car_speed slider: true min: 0.0 max: 200.0 {
	}
	parameter "Ele_car Speed" category: "Speed" var: ele_car_speed slider: true min: 0.0 max: 200.0 {
	}
	
	parameter "SoC Consumption Max" category: "SoC Consumption" var: bat_cons_max slider: true min: 0.0 max: 1.0 {
	}
	parameter "SoC Consumption Min" category: "SoC Consumption" var: bat_cons_min slider: true min: 0.0 max: 1.0 {
	}	
	parameter "Charging Coefficient" var: charging_coef category: "Convenience Coefficient" ; 
	parameter "Waiting Coefficient" var: waiting_coef category: "Convenience Coefficient" ; 
	parameter "Distance Coefficient" var: distance_coef category: "Convenience Coefficient" ; 
	parameter "Rush Activity" category: "Bool" var: have_rush;
	
	
	
	
	//parameter "Additional Charging Station" category: "Param" var: charging_stations slider: true min: 0 max: 5 {}
	
	//	parameter "Motorbike" category: "Param" var: motos slider: true min: 0 max: 2000 {
	//		ask world {
	//			do update_motorbike_population(motos);
	//		}
	//
	//	}
	//	
	output synchronized: true	{
		layout 1 consoles: false controls: true navigator: false editors: false toolbars: false;
		display "Chart" type: 2d refresh: every(10 #cycle) {
			chart "Amount of customer served" type: histogram size: {0.5, 0.5} position: {0, 0.5}{
				datalist charging_station collect (each.name)  value: charging_station collect (each.served_customer);
			}
			
			chart "Convenience Factor" type: histogram size: {1.0, 0.5}{
				datalist charging_station collect (each.name)  value: charging_station collect (each.convenience_factor);
			}
			
			chart "Power_consumption" type: series size: {0.5, 0.5} position: {0.5, 0.5}{
				datalist charging_station collect (each.name)  value: charging_station collect (each.power_consumed);
			}
			
		}
		
		
		display "Inconvenience Parameters" type: 2d refresh: every(10 #cycle) {
			chart "Avg Total Waiting Time" type: histogram size: {0.5, 0.5} position: {0, 0.5}{
				datalist charging_station collect (each.name)  value: charging_station collect (each.get_average_waiting_time());
			}
			chart "Avg Total Charging Time" type: histogram size: {1.0, 0.5}{
				datalist charging_station collect (each.name)  value: charging_station collect (each.get_average_charging_time());
			}
			chart "Avg Total Distane Travel" type: histogram size: {0.5, 0.5} position: {0.5, 0.5}{
				datalist charging_station collect (each.name)  value: charging_station collect (each.get_total_distance());
			}
		}
		
//		display "Display2"{
//			chart "Amount of customer served" type: histogram {
//				datalist charging_station collect (each.name)  value: charging_station collect (each.served_customer);
//			}
//			
//		}
//		
//		display "Display1" {


//		display "lost_car"{
//			chart "Lost Car Location" type: scatter {
//				data "Lost Cars" value: (lost_car_location collect (each.x) , lost_car_location collect (each.y)) accumulate_values: true line_visible: false;
//			}
//		}
////		
		display Computer virtual: false type: 3d toolbar: true background: #white axes: false antialias:false{
			species road {
				draw self.shape + 1 color: color_road;
			}

			species car aspect: icon;

			species private_ev aspect: icon;
			species taxi_ev aspect: icon;
			
			species rush_hour_car aspect: icon;
			species rush_hour_private aspect: icon;
			
			species rush_hour_taxi aspect: icon;

			species building {
				draw self.shape color: color_outer_building;
			}

			species charging_station aspect: base;
			species intersection;

			//species intersection aspect: base;
			//		agents "Vehicles" value: (agents of_generic_species (vehicle)) where (each.current_road != nil) {
			//				draw rectangle(vehicle_length * 10, lane_width * num_lanes_occupied * 5) at: shift_pt color: type = CAR ? color_car : color_EVs rotate: self.heading;
			//			}
		}
	
	}
	
}
	experiment "Headless Runme" autorun: true type: batch until: (day_counter = 2)	{
		output synchronized: true	{
			display "chart" type: 2d refresh: every(10 #cycle) autosave: day_counter = 2 {
				chart "Amount of customer served" type: histogram size: {0.5, 0.5} position: {0, 0.5}{
					datalist charging_station collect (each.name)  value: charging_station collect (each.served_customer);
				}
				
				chart "Convenience Factor" type: histogram size: {1.0, 0.5}{
					datalist charging_station collect (each.name)  value: charging_station collect (each.convenience_factor);
				}
				
				chart "Power_consumption" type: series size: {0.5, 0.5} position: {0.5, 0.5}{
					datalist charging_station collect (each.name)  value: charging_station collect (each.power_consumed);
				}
			
			}
		}
	}
	
	experiment "Display Lost EV" type: gui{
			species road {
				draw self.shape + 4 color: color_road;
			}
			species building {
				draw self.shape color: color_outer_building;
			}
			
	}