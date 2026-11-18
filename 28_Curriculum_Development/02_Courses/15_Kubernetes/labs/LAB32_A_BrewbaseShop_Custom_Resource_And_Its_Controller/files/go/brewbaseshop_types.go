/*
Copyright 2026 The Brewbase course authors.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

package v1

import (
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
)

// BrewbaseShopSpec is the desired state of one Brewbase shop.
// +kubebuilder:validation:XValidation:rule="self.shopName.matches('^[a-z][a-z0-9-]*$')",message="shopName must be lowercase letters, digits and dashes, starting with a letter"
// +kubebuilder:validation:XValidation:rule="!has(self.menu) || 'index.html' in self.menu",message="a menu must contain an index.html entry"
type BrewbaseShopSpec struct {
	// ShopName is the public name of the shop.
	// +kubebuilder:validation:MinLength=3
	// +kubebuilder:validation:MaxLength=40
	ShopName string `json:"shopName"`

	// Replicas is the number of web pods that serve the shop.
	// +kubebuilder:validation:Minimum=1
	// +kubebuilder:validation:Maximum=10
	Replicas int32 `json:"replicas"`

	// Menu maps file names to content; it becomes the web root of the shop.
	// +optional
	Menu map[string]string `json:"menu,omitempty"`
}

// BrewbaseShopStatus is the observed state.
type BrewbaseShopStatus struct {
	// Phase is Progressing until all replicas are ready, then Ready.
	// +optional
	Phase string `json:"phase,omitempty"`

	// ReadyReplicas is the number of ready pods in the shop's Deployment.
	// +optional
	ReadyReplicas int32 `json:"readyReplicas,omitempty"`
}

// +kubebuilder:object:root=true
// +kubebuilder:subresource:status
// +kubebuilder:resource:shortName=bshop
// +kubebuilder:printcolumn:name="Shop",type=string,JSONPath=`.spec.shopName`
// +kubebuilder:printcolumn:name="Desired",type=integer,JSONPath=`.spec.replicas`
// +kubebuilder:printcolumn:name="Ready",type=integer,JSONPath=`.status.readyReplicas`
// +kubebuilder:printcolumn:name="Phase",type=string,JSONPath=`.status.phase`
// +kubebuilder:printcolumn:name="Age",type=date,JSONPath=`.metadata.creationTimestamp`

// BrewbaseShop is the Schema for the brewbaseshops API.
type BrewbaseShop struct {
	metav1.TypeMeta   `json:",inline"`
	metav1.ObjectMeta `json:"metadata,omitempty"`

	Spec   BrewbaseShopSpec   `json:"spec"`
	Status BrewbaseShopStatus `json:"status,omitempty"`
}

// +kubebuilder:object:root=true

// BrewbaseShopList contains a list of BrewbaseShop.
type BrewbaseShopList struct {
	metav1.TypeMeta `json:",inline"`
	metav1.ListMeta `json:"metadata,omitempty"`
	Items           []BrewbaseShop `json:"items"`
}

func init() {
	SchemeBuilder.Register(&BrewbaseShop{}, &BrewbaseShopList{})
}
